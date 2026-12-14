## A new look and deeper diagnostics

- **New design:** five sections (Home, Signal, Nearby, Tracker, ISP), each with its own colour, plus a live connection path on Home. Looping animations stop when the device asks for reduced motion.
- **Signal:** a summary card for Wi-Fi and mobile data with a signal rating, what the connection is good for, likely problems with a fix, and a rough distance estimate. Phones with two SIMs show both.
- **Nearby:** a channel map for 2.4 and 5 GHz that suggests the least crowded channel.
- **Tracker:** route trace as a timeline with home, carrier and internet zones, the biggest delay jump, and an optional lookup of who owns each public hop.
- **ISP:** average speed by time of day, a private star rating, plan speed and note per provider, and a copyable ISP report without your IP address. All of it stays on this device.
- Bangla and English for every new screen.

## Downloads

- **Windows x64 setup** installs the desktop app. The **Windows x64 ZIP** is the portable package. The installer is unsigned.
- Install the APK on Android. An asset named **android-qa.apk** uses the QA application ID and a debug signing certificate. Test Wi-Fi scanning, permissions, and SIM readings on your device.
- The **Linux x64 endpoint ZIP** is for self-hosting the speed-test server.
- Use **SHA256SUMS.txt** to verify downloads. The Android signing JSON is read by the updater.
