# RAR NetCare PRO

Windows-first C++20 network measurement prototype. The command-line client runs
a single HTTP/1.1 stream in each direction and emits a versioned JSON report.
The bundled Python endpoint provides reproducible loopback tests. Use its
results to validate the measurement pipeline before benchmarking a real network.

## Build

Requirements: CMake 3.23+, a C++20 compiler, and libcurl 7.86+. Python 3.10+
is needed for the local endpoint and smoke tests.

On Windows with Visual Studio Build Tools, run the following in PowerShell
after installing vcpkg and setting `VCPKG_ROOT` to its installation directory.

```powershell
& "$env:VCPKG_ROOT/vcpkg.exe" install curl:x64-windows
cmake -S . -B build -A x64 "-DCMAKE_TOOLCHAIN_FILE=$env:VCPKG_ROOT/scripts/buildsystems/vcpkg.cmake" -DVCPKG_TARGET_TRIPLET=x64-windows
cmake --build build --config Release
ctest --test-dir build -C Release --output-on-failure
```

On Linux, install the libcurl development package. Use a distribution with
libcurl 7.86 or later, such as Ubuntu 24.04.

```sh
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
ctest --test-dir build --output-on-failure
```

## Run locally

Start the endpoint in a separate terminal. It binds only to IPv4 loopback and
paces traffic at 2 MiB/s by default so the loaded probe phases can collect samples.

```powershell
python lab/endpoint.py
```

```powershell
.\build\Release\netcare-pro.exe http://127.0.0.1:8787 1
```

On Linux, use `python3` and `./build/netcare-pro`. The last argument is the
payload limit per direction, from 1 to 64 MiB, with a default of 8 MiB.
The client accepts HTTPS origins, plus plain HTTP for loopback development.
There is no default public target. Proxies and redirects are disabled so the
reported origin identifies the requested destination. The lab endpoint is for
local testing. It does not implement public-service authentication or quotas.

## Read the result

| Field | Meaning |
| --- | --- |
| Download | Validates the requested payload length. The rate divides bytes after the first received body chunk by the time from the first to the last chunk. |
| Upload | Validates the byte count and elapsed receive time reported by the selected endpoint. The rate uses the server's receive window. |
| Idle latency | Median successful HTTP probe time after one warm-up probe. The report carries success and failure counts. |
| Loaded latency | Same probe metric on a separate connection during each transfer request. It includes application service time and may include connection setup on reconnect. |
| Unavailable metrics | A duration below 100 ms yields a null rate. Fewer than three successful probes yields a null median. |
| Transfer failure | A failed transfer or invalid acknowledgement exits with a nonzero status and an error on stderr. |

The reported rates are application-payload throughput to the specified
endpoint. Probe failure counts refer to HTTP requests. Fixed payload sizes
can leave too few observations on a fast path.

## Endpoint protocol

- `GET /probe` returns HTTP 204.
- `GET /download?bytes=N` returns HTTP 200 and exactly N uncompressed payload bytes.
- `POST /upload` accepts the declared uncompressed payload and returns HTTP 200 with
  a body in the form `netcare-v1 N receive_microseconds` followed by a newline,
  after reading the full body.

The prototype milestone covers the client, endpoint contract, and repeatable
smoke tests. A controlled Dart/C++ comparison, adaptive windows, Flutter UI
integration, and Android packaging are follow-up work.

## Windows portable download and HTTPS endpoint

GitHub Releases hosts the Windows x64 installer, portable ZIP and Linux x64 endpoint
package. To install, run the Setup executable, open RAR NetCare PRO from Start and
select **Start Test**. The Windows release defaults to a public Cloudflare edge
measurement using 8 MiB per direction. Verify downloads against the release SHA-256 file.
On Windows, extract the ZIP, then run `netcare-endpoint.exe -demo`. In a
separate terminal, run `netcare-pro.exe http://127.0.0.1:8787 1` from the same
directory. The preview executables are unsigned.

For an authenticated endpoint on your own server, see the
[HTTPS endpoint instructions](server/README.md). The local demo uses no
credentials. For HTTPS, the client reads the bearer credential from
`NETCARE_ENDPOINT_TOKEN` when provided and verifies the server certificate.

## Windows and Android dashboard

The Flutter app in `app/` opens as a full workspace with Overview,
Diagnostics, local History, foreground Monitor and bilingual Settings.
Start Test uses an anonymous public Cloudflare endpoint by default on
Windows and Android. Quick, Balanced and Deep transfer up to 2, 8 and
16 MiB of combined payload, respectively. The test reports throughput,
jitter and idle and loaded HTTP latency to that endpoint. Custom HTTPS
and device-only demo modes are available in Settings. An optional access
token for a custom endpoint stays in memory for the current app session.

The feature screens and diagnostics were adapted from the user-owned
[NetCare 1.1.2 source](https://github.com/ruhulaminrevens/netcare/tree/0161ea444bdfdc18af6a99837b85151f257bcf28).
The original license is in `app/LICENSE.netcare`.

Windows runs the C++ executable bundled beside the Flutter runner.
Android uses the Dart measurement engine with the same endpoint contract
and supports the embedded local demo. The release pipeline builds a QA
APK under `com.ruhulaminrevens.netcare_pro.qa` until stable signing is
configured. Production artifacts use `com.ruhulaminrevens.netcare_pro`.

To build source locally, install Flutter 3.50.1, Python 3 and the
corresponding Android or Windows toolchain. From `app/`, generate the
platform files and apply the NetCare overlay.

```sh
flutter create --no-pub --platforms=android --org com.ruhulaminrevens --project-name netcare_pro .
python3 tool/configure_platform.py android
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

For Windows, use `windows` in both configuration commands, run
`flutter build windows --release`, and copy the C++ `netcare-pro.exe` from
the root CMake build beside the Flutter runner.

To enable signed Android releases, configure these GitHub Actions Secrets
before building a new version.

- `NETCARE_ANDROID_KEYSTORE_B64` for the base64-encoded keystore.
- `NETCARE_ANDROID_STORE_PASSWORD` for the keystore password.
- `NETCARE_ANDROID_KEY_ALIAS` for the key alias.
- `NETCARE_ANDROID_KEY_PASSWORD` for the key password.

The Android QA package is intended for device verification through
sideloading. Publishing on Google Play is a separate step.
