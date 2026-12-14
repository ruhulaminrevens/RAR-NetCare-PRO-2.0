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

The Flutter app in `app/` opens as a full workspace with five sections:
**Home** (live connection status, the path from the provider to this device,
and the speed test), **Signal**, **Nearby**, **Tracker** and **ISP**. Local
History and bilingual Settings open from the top bar. Each section has its
own accent colour from the shared design system in `app/lib/design/`
(tokens, theme and components). Looping status animations stop when the
device asks for reduced motion.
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

### App updates

Windows and Android check the public GitHub release feed on startup by
default. When the app returns to the foreground, it checks again if the
previous check was at least fifteen minutes ago. In **Settings → App updates**,
use **Check for updates** at any time or adjust automatic checks.

The updater matches the installed build's platform and Android package.
It opens trusted GitHub downloads or release details in the browser. The
Windows installer and Android system installer handle installation.
Android downloads are offered as an in-place update when the published
certificate fingerprint matches the installed app. The release page remains
available if signing compatibility is unknown or differs.

For repeatable updates to the separate QA package, configure a persistent QA
keystore in GitHub Actions. Use **NETCARE_ANDROID_QA_KEYSTORE_B64**,
**NETCARE_ANDROID_QA_STORE_PASSWORD**, **NETCARE_ANDROID_QA_KEY_ALIAS** and
**NETCARE_ANDROID_QA_KEY_PASSWORD**. The existing production signing
configuration takes precedence. Pull-request packages continue using debug
signing. QA packages produced with a different certificate require Android's
normal signing-compatible migration or a separately planned fresh install.

### Android network diagnostics

Open **Signal** for **Wi-Fi**, **Mobile data** and **Devices**, and
**Nearby** for the access-point scan. **Wi-Fi** displays radio signal,
band, channel and negotiated link rates, plus gateway and DNS details when Wi-Fi
is the active connection. **Nearby Wi-Fi** lists observed access points,
filters by band, shows per-channel counts and marks same-channel or overlapping
networks. Check each observation's age when Android returns cached results.
**Mobile data** displays available LTE/5G and SIM details, phone settings and
the current internet transport. Its speed-test shortcut opens the existing
measurement screen and uses the phone's active internet route.

Android requests precise location for Wi-Fi identifiers, nearby scans and
cell observations, and phone permission for SIM and mobile-data status.
The screen works with partial access and keeps its observations in memory
on the device. Link rates and Android bandwidth estimates have their own
labels. NetCare's measured speed tests remain in Home and History.
**Settings → Appearance** supports Dark, Light and Auto.

### Full Check, Live latency, and route diagnostics

Open **Full Check** from Home, or open **Tracker → Monitor**. Start the three-minute
check, or stop early to save the completed rounds. The latest report stays on
this device and can be copied. Continuous Live latency samples the selected
targets while Monitor is visible. Timings identify the probe method. The
Android monitor checks the active route before and after a sampling round and
discards that round's latency if the route changes.

On Android, **Signal** adds a 60-second signal
recording for the current Wi-Fi and serving cellular observations. **Devices**
can look for advertised Wi-Fi services and nearby Bluetooth LE advertisements.
Counts refer to the scan results. **Tracker → Route trace** and **CDN**
offer an on-demand ICMP route trace on Windows and where Android supports the
IPv4 ping command, plus DNS addresses and TCP latency to sample provider
domains. DNS and latency describe routing observations. Cache locations need
additional evidence.

### Signal, Nearby, Tracker and ISP insights

**Signal** opens with a summary card for Wi-Fi and for mobile data: a
four-level rating, what the signal is good enough for (browsing, video
calls, HD video, gaming, 4K), likely problems with a suggested fix, and a
rough distance. Wi-Fi distance is a log-distance estimate from RSSI and
band. Mobile distance appears only for LTE, from the timing advance, and is
labelled as an estimate. Phones with more than one SIM show a chip for each
subscription.

**Nearby** draws a channel map for the 2.4 and 5 GHz bands and suggests the
least crowded non-DFS channel. It only advises; changing the router's
channel is left to the user.

**Tracker → Route trace** shows the hops as a timeline with the home,
carrier-NAT and internet zones and the biggest delay jump. **Look up hop
owners** asks ipwho.is (free, no key) for the network owner of public hop
addresses only, when the user presses it.

**ISP** shows average download by time of day, and keeps a star rating,
plan speed and note for each provider on this device only. **Copy report**
copies a plain-text ISP report without the IP address. Nothing in the ISP
tab is sent anywhere.

### Remaining feature scope

| Area | Planned behavior |
| --- | --- |
| Wi-Fi and nearby devices | Signal camera and Wi-Fi calling status on supported devices. Airtime needs its own credible measurement source. |
| Mobile data | Per-SIM cell readings and cellular-bound speed tests. Tower distance beyond the LTE timing-advance estimate needs a verified tower location source. |
| Tracker | User-started per-app connection metadata and usage. App tracking needs a local VPN implementation and Android consent. |
| ISP directory and support | Map and list with nearby coverage, plan filters and shared comparison (private ratings and a copyable report already work on the device). Verified complaints, report history, status notifications and an ISP support portal need provider enrollment and a backend. Share a diagnostic report after explicit approval. Any remote router assistance should use a supported ISP workflow with a time-limited, revocable customer approval. |
| Accounts and technician jobs | Google and verified email sign-in, customer and technician roles, provider/admin access, jobs, applications, offers, hires and notifications. A backend is needed for identity, access control, moderation and delivery. |
