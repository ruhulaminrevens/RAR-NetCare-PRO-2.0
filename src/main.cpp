#include <curl/curl.h>

#include <algorithm>
#include <array>
#include <atomic>
#include <charconv>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <cstdlib>
#include <iomanip>
#include <iostream>
#include <locale>
#include <memory>
#include <optional>
#include <random>
#include <stdexcept>
#include <string>
#include <string_view>
#include <thread>
#include <utility>
#include <vector>

namespace {
using Clock = std::chrono::steady_clock;
using namespace std::chrono_literals;

constexpr std::uint64_t mib = 1024 * 1024;
constexpr std::uint64_t max_bytes = 64 * mib;
constexpr std::size_t idle_samples = 7;
constexpr auto probe_interval = 100ms;

template <typename Integer>
Integer parse_integer(std::string_view text) {
    Integer value{};
    const auto [end, error] = std::from_chars(text.data(), text.data() + text.size(), value);
    if (error != std::errc{} || end != text.data() + text.size()) {
        throw std::runtime_error("Expected an unsigned decimal integer");
    }
    return value;
}

std::string endpoint_origin(const char* value) {
    using Url = std::unique_ptr<CURLU, decltype(&curl_url_cleanup)>;
    const Url url(curl_url(), curl_url_cleanup);
    if (!url || curl_url_set(url.get(), CURLUPART_URL, value, CURLU_DISALLOW_USER) != CURLUE_OK) {
        throw std::runtime_error("Expected an HTTPS origin or an HTTP loopback origin");
    }
    const auto part = [&](CURLUPart field) {
        char* raw = nullptr;
        curl_url_get(url.get(), field, &raw, 0);
        const std::unique_ptr<char, decltype(&curl_free)> result(raw, curl_free);
        return result ? std::string(result.get()) : std::string{};
    };
    const auto scheme = part(CURLUPART_SCHEME);
    const auto host = part(CURLUPART_HOST);
    const bool loopback = host == "127.0.0.1" || host == "[::1]";
    if ((scheme != "https" && !(scheme == "http" && loopback)) ||
        host.empty() || !part(CURLUPART_ZONEID).empty() ||
        host.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._:[]") !=
            std::string::npos ||
        part(CURLUPART_PATH) != "/" ||
        std::string_view(value).find_first_of("?#") != std::string_view::npos) {
        throw std::runtime_error("Use an origin only. Plain HTTP requires a loopback address");
    }
    const auto port = part(CURLUPART_PORT);
    return scheme + "://" + host + (port.empty() ? "" : ":" + port);
}

struct Download {
    std::uint64_t expected = 0;
    std::uint64_t bytes = 0;
    std::uint64_t first_chunk_bytes = 0;
    std::optional<Clock::time_point> first;
    Clock::time_point last{};
};

std::size_t download_chunk(char*, std::size_t size, std::size_t count, void* context) {
    auto& result = *static_cast<Download*>(context);
    const auto bytes = size * count;
    if (bytes > result.expected - result.bytes) return 0;
    if (bytes == 0) return 0;
    result.last = Clock::now();
    if (!result.first) {
        result.first = result.last;
        result.first_chunk_bytes = bytes;
    }
    result.bytes += bytes;
    return bytes;
}

struct Upload {
    std::uint64_t remaining;
    std::size_t offset = 0;
    const std::array<char, 64 * 1024>& payload;
};

std::size_t upload_chunk(char* data, std::size_t size, std::size_t count, void* context) {
    auto& source = *static_cast<Upload*>(context);
    const auto bytes = std::min<std::uint64_t>(
        {size * count, source.remaining, source.payload.size() - source.offset});
    std::memcpy(data, source.payload.data() + source.offset, static_cast<std::size_t>(bytes));
    source.remaining -= bytes;
    source.offset = (source.offset + static_cast<std::size_t>(bytes)) % source.payload.size();
    return static_cast<std::size_t>(bytes);
}

struct Reply {
    std::array<char, 128> bytes{};
    std::size_t length = 0;
};

std::size_t reply_chunk(char* data, std::size_t size, std::size_t count, void* context) {
    auto& reply = *static_cast<Reply*>(context);
    const auto bytes = size * count;
    if (bytes > reply.bytes.size() - reply.length) return 0;
    std::memcpy(reply.bytes.data() + reply.length, data, bytes);
    reply.length += bytes;
    return bytes;
}

void validate_token(std::string_view token) {
    constexpr std::string_view allowed =
        "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~+/=";
    if (token.size() < 32 || token.size() > 256 ||
        token.find_first_not_of(allowed) != std::string_view::npos) {
        throw std::runtime_error("NETCARE_ENDPOINT_TOKEN must be 32–256 bearer-token characters");
    }
}

class Http {
public:
    explicit Http(const std::string& token)
        : handle_(curl_easy_init(), curl_easy_cleanup), token_(token) {
        if (!handle_) throw std::runtime_error("Could not allocate an HTTP session");
    }

    void prepare(const std::string& url, long timeout_ms) {
        curl_easy_reset(handle_.get());
        set(CURLOPT_URL, url.c_str());
        set(CURLOPT_PROTOCOLS_STR, "https,http");
        set(CURLOPT_FOLLOWLOCATION, 0L);
        set(CURLOPT_PROXY, "");
        if (url.starts_with("https://")) {
            if (!token_.empty()) {
                set(CURLOPT_HTTPAUTH, static_cast<long>(CURLAUTH_BEARER));
                set(CURLOPT_XOAUTH2_BEARER, token_.c_str());
            }
            if (const auto* ca_file = std::getenv("NETCARE_CA_FILE"); ca_file && *ca_file) {
                set(CURLOPT_CAINFO, ca_file);
            }
        }
        set(CURLOPT_NOSIGNAL, 1L);
        set(CURLOPT_HTTP_VERSION, static_cast<long>(CURL_HTTP_VERSION_1_1));
        set(CURLOPT_SSL_VERIFYPEER, 1L);
        set(CURLOPT_SSL_VERIFYHOST, 2L);
        set(CURLOPT_CONNECTTIMEOUT_MS, 2000L);
        set(CURLOPT_TIMEOUT_MS, timeout_ms);
        set(CURLOPT_ACCEPT_ENCODING, "identity");
        set(CURLOPT_HTTP_CONTENT_DECODING, 0L);
    }

    template <typename T>
    void set(CURLoption option, T value) {
        if (curl_easy_setopt(handle_.get(), option, value) != CURLE_OK) {
            throw std::runtime_error("Could not configure the HTTP session");
        }
    }

    void receive(Reply& reply) {
        set(CURLOPT_WRITEFUNCTION, reply_chunk);
        set(CURLOPT_WRITEDATA, &reply);
    }

    void perform(long expected_status) {
        const auto code = curl_easy_perform(handle_.get());
        if (code != CURLE_OK) throw std::runtime_error(curl_easy_strerror(code));
        long status = 0;
        curl_easy_getinfo(handle_.get(), CURLINFO_RESPONSE_CODE, &status);
        if (status == 429) throw std::runtime_error("Public test limit reached. Try again later.");
        if (status != expected_status) {
            throw std::runtime_error("Unexpected HTTP status " + std::to_string(status));
        }
        curl_header* encoding = nullptr;
        const auto header_status =
            curl_easy_header(handle_.get(), "Content-Encoding", 0, CURLH_HEADER, -1, &encoding);
        if (header_status == CURLHE_OK &&
            (encoding->amount != 1 || std::string_view(encoding->value) != "identity")) {
            throw std::runtime_error("Unexpected content encoding");
        }
    }

private:
    std::unique_ptr<CURL, decltype(&curl_easy_cleanup)> handle_;
    const std::string& token_;
};

struct Latency {
    std::vector<double> successful_ms;
    std::size_t failures = 0;
};

void sample_latency(Http& http, const std::string& url, Latency& samples,
                    const std::atomic_bool* transferring = nullptr) {
    const auto start = Clock::now();
    Reply reply;
    bool succeeded = false;
    try {
        http.prepare(url, 800);
        http.receive(reply);
        http.perform(204);
        succeeded = true;
    } catch (const std::runtime_error&) {
        // Transport and HTTP failures count as probe failures.
    }
    const auto elapsed = std::chrono::duration<double, std::milli>(Clock::now() - start).count();
    if (transferring && !transferring->load()) return;
    if (succeeded) samples.successful_ms.push_back(elapsed);
    else ++samples.failures;
}

struct Transfer {
    std::uint64_t bytes;
    std::uint64_t measurement_bytes;
    double duration_ms;
    std::string_view basis;
};

Transfer download(Http& http, const std::string& origin, std::uint64_t bytes) {
    Download result{};
    result.expected = bytes;
    http.prepare(origin + "/download?bytes=" + std::to_string(bytes), 30000);
    http.set(CURLOPT_WRITEFUNCTION, download_chunk);
    http.set(CURLOPT_WRITEDATA, &result);
    http.perform(200);
    if (result.bytes != bytes || !result.first) {
        throw std::runtime_error("Download byte count does not match the request");
    }
    const auto elapsed = std::chrono::duration<double, std::milli>(
        result.last - *result.first).count();
    return {result.bytes, result.bytes - result.first_chunk_bytes, elapsed,
            "client_first_to_last_body_chunk"};
}

Transfer upload(Http& http, const std::string& origin, std::uint64_t bytes) {
    std::array<char, 64 * 1024> payload{};
    std::mt19937 engine(7127);
    for (char& byte : payload) byte = static_cast<char>(engine() & 0x7fU);
    Upload source{bytes, 0, payload};
    Reply reply;
    http.prepare(origin + "/upload", 30000);
    http.set(CURLOPT_POST, 1L);
    http.set(CURLOPT_POSTFIELDSIZE_LARGE, static_cast<curl_off_t>(bytes));
    http.set(CURLOPT_READFUNCTION, upload_chunk);
    http.set(CURLOPT_READDATA, &source);
    http.receive(reply);
    const auto start = Clock::now();
    http.perform(200);
    const auto client_ms =
        std::chrono::duration<double, std::milli>(Clock::now() - start).count();
    std::string_view acknowledgement(reply.bytes.data(), reply.length);
    constexpr std::string_view server_prefix = "netcare-v1 ";
    constexpr std::string_view client_prefix = "netcare-v2 ";
    const bool client_timed = acknowledgement.starts_with(client_prefix);
    const auto prefix = client_timed ? client_prefix : server_prefix;
    const auto separator = acknowledgement.find(' ', prefix.size());
    if (!acknowledgement.starts_with(prefix) || !acknowledgement.ends_with('\n') ||
        separator == std::string_view::npos) {
        throw std::runtime_error("Invalid upload acknowledgement");
    }
    acknowledgement.remove_suffix(1);
    const auto received = parse_integer<std::uint64_t>(
        acknowledgement.substr(prefix.size(), separator - prefix.size()));
    if (source.remaining != 0 || received != bytes) {
        throw std::runtime_error("Upload acknowledgement does not match the transfer");
    }
    if (client_timed) {
        if (acknowledgement.substr(separator + 1) != "client-window") {
            throw std::runtime_error("Invalid upload acknowledgement timing basis");
        }
        return {received, received, client_ms, "client_request_window_receipt_verified"};
    }
    const auto elapsed_us = parse_integer<std::uint64_t>(acknowledgement.substr(separator + 1));
    if (elapsed_us == 0 || elapsed_us > 30000000) {
        throw std::runtime_error("Invalid server upload duration");
    }
    return {received, received, static_cast<double>(elapsed_us) / 1000.0, "server_receive_window"};
}

template <typename Measure>
Transfer under_load(Http& probe, const std::string& url, Latency& samples, Measure measure) {
    std::atomic_bool transferring{true};
    std::jthread sampler([&](std::stop_token stop) {
        while (!stop.stop_requested()) {
            const auto next = Clock::now() + probe_interval;
            sample_latency(probe, url, samples, &transferring);
            std::this_thread::sleep_until(next);
        }
    });
    try {
        const auto result = measure();
        transferring.store(false);
        return result;
    } catch (...) {
        transferring.store(false);
        throw;
    }
}

double median(std::vector<double>& values) {
    std::sort(values.begin(), values.end());
    return (values[(values.size() - 1) / 2] + values[values.size() / 2]) / 2.0;
}

void print_latency(Latency samples) {
    auto& values = samples.successful_ms;
    std::cout << "{\"successful_probes\":" << values.size()
              << ",\"failed_probes\":" << samples.failures << ",\"median_ms\":";
    if (values.size() < 3) {
        std::cout << "null,\"jitter_ms\":null";
    } else {
        std::vector<double> deltas;
        deltas.reserve(values.size() - 1);
        for (std::size_t i = 1; i < values.size(); ++i) {
            deltas.push_back(std::abs(values[i] - values[i - 1]));
        }
        std::cout << median(values) << ",\"jitter_ms\":" << median(deltas);
    }
    std::cout << '}';
}

void print_transfer(const Transfer& result) {
    std::cout << "{\"bytes\":" << result.bytes << ",\"measurement_bytes\":" << result.measurement_bytes
              << ",\"duration_ms\":" << result.duration_ms
              << ",\"basis\":\"" << result.basis << "\",\"mbps\":";
    if (result.duration_ms < 100.0) std::cout << "null";
    else std::cout << static_cast<double>(result.measurement_bytes) * 8.0 / (result.duration_ms * 1000.0);
    std::cout << '}';
}

void print_stage(std::string_view stage) {
    const auto* enabled = std::getenv("NETCARE_PROGRESS");
    if (enabled != nullptr && std::string_view(enabled) == "1") {
        std::cerr << "stage=" << stage << '\n';
    }
}

void run(const std::string& origin, std::uint64_t bytes) {
    std::string token;
    if (const auto* configured = std::getenv("NETCARE_ENDPOINT_TOKEN"); configured && *configured) {
        token = configured;
        validate_token(token);
    }
    Http probe(token);
    Http transfer(token);
    const auto probe_url = origin + "/probe";
    print_stage("idle");
    Latency warmup;
    sample_latency(probe, probe_url, warmup);
    if (warmup.successful_ms.empty()) throw std::runtime_error("Test endpoint probe failed");
    Latency idle;
    for (std::size_t i = 0; i < idle_samples; ++i) {
        if (i != 0) std::this_thread::sleep_for(probe_interval);
        sample_latency(probe, probe_url, idle);
    }

    print_stage("download");
    Latency download_latency;
    const auto downloaded = under_load(probe, probe_url, download_latency,
                                       [&] { return download(transfer, origin, bytes); });
    print_stage("upload");
    Latency upload_latency;
    const auto uploaded = under_load(probe, probe_url, upload_latency,
                                     [&] { return upload(transfer, origin, bytes); });

    std::cout << std::fixed << std::setprecision(3)
              << "{\"schema_version\":1,\"endpoint\":\"" << origin
              << "\",\"http_version\":\"1.1\",\"streams_per_direction\":1"
              << ",\"payload_budget_bytes_per_direction\":" << bytes << ",\"download\":";
    print_transfer(downloaded);
    std::cout << ",\"upload\":";
    print_transfer(uploaded);
    std::cout << ",\"https_or_loopback_http_latency\":{\"idle\":";
    print_latency(std::move(idle));
    std::cout << ",\"during_download_request\":";
    print_latency(std::move(download_latency));
    std::cout << ",\"during_upload_request\":";
    print_latency(std::move(upload_latency));
    std::cout << "}}\n";
}
}  // namespace

int main(int argc, char** argv) {
    std::cout.imbue(std::locale::classic());
    if (argc < 2 || argc > 3) {
        std::cerr << "Usage: netcare-pro <https-origin|http-loopback-origin> [MiB-per-direction]\n";
        return 2;
    }
    if (curl_global_init(CURL_GLOBAL_DEFAULT) != CURLE_OK) {
        std::cerr << "Could not initialize libcurl\n";
        return 1;
    }
    const std::unique_ptr<void, decltype([](void*) { curl_global_cleanup(); })> cleanup(
        static_cast<void*>(&argc));
    try {
        const auto budget = argc == 3 ? parse_integer<std::uint64_t>(argv[2]) : 8;
        if (budget == 0 || budget > max_bytes / mib) {
            throw std::runtime_error("Payload budget must be from 1 to 64 MiB per direction");
        }
        run(endpoint_origin(argv[1]), budget * mib);
    } catch (const std::exception& error) {
        std::cerr << "Measurement failed: " << error.what() << '\n';
        return 1;
    }
}
