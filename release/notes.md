## RAR NetCare PRO 0.2.0

- Windows x64 portable app with a responsive test dashboard, one-click local demo, C++20 measurement engine, cancellation and JSON export.
- Android APK with the same dashboard and a Dart implementation of the measurement protocol. The `android-qa.apk` asset uses a QA application ID and debug signing for sideload testing. A permanently signed production build requires the owner's Android signing key.
- Live results require a compatible HTTPS endpoint. The standalone Linux x64 endpoint remains available for operators. No public endpoint is configured.
- Windows binaries are unsigned. Use `SHA256SUMS.txt` to check downloaded files.
