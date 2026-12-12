## App updates

- Windows and Android now look for newer platform builds when the app opens. Manage automatic checks in **Settings → App updates** or use **Check for updates** there.
- The update panel opens the Windows installer, a signing-compatible Android APK, or the GitHub release page. It shows the version and identifies prereleases.
- Android release assets now include the public signing fingerprint used to determine whether an APK can be installed over the current app. For persistent QA signing, see the repository README.
- The Full Check, Live Latency, Android discovery, Signal History and Route/CDN diagnostics remain available.

## Downloads

- **Windows x64 setup** installs the desktop app. The **Windows x64 ZIP** is the portable package. The installer is unsigned.
- Install the APK on Android. An asset named **android-qa.apk** uses the QA application ID and a debug signing certificate. Test Wi-Fi scanning, permissions, and SIM readings on your device.
- The **Linux x64 endpoint ZIP** is for self-hosting the speed-test server.
- Use **SHA256SUMS.txt** to verify downloads. The Android signing JSON is read by the updater.
