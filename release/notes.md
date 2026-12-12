## Network diagnostics and appearance

- On Android, open **Diagnostics → Android network** to see Wi-Fi signal, channel, negotiated link rates, and available gateway and DNS details.
- Nearby Wi-Fi shows access points by band, overlapping channels, per-channel counts, and the age of cached scan results.
- Mobile Data shows available LTE and 5G signal and cell details, SIM information, and the phone's active internet route. The speed-test shortcut opens the existing measurement screen.
- Settings adds **Auto** appearance alongside Dark and Light. Existing appearance preferences are retained.
- Windows packaging supplies the ZIP extraction tool needed by Flutter on the runner.

## Downloads

- **Windows x64 setup** installs the desktop app. The **Windows x64 ZIP** is the portable package. The installer is unsigned.
- Install the APK on Android. An asset named **android-qa.apk** uses the QA application ID and a debug signing certificate. Test Wi-Fi scanning, permissions, and SIM readings on your device.
- The **Linux x64 endpoint ZIP** is for self-hosting the speed-test server.
- Use **SHA256SUMS.txt** to verify downloads.
