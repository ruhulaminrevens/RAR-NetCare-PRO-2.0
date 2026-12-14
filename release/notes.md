## Speed in MB/s, dedicated or shared IP, and router tuning

- **MB/s:** Home, results and History show MB/s next to Mbps, so 75 Mbps reads as about 9.4 MB/s, the figure a download shows.
- **Your IP: dedicated or shared?** A new ISP card says whether your line has its own public IP or one shared with other customers (CGNAT), whether it changes, and how steady your speed has been. When the router supports UPnP or NAT-PMP, the app reads the router's WAN IP itself; otherwise it shows how to find it.
- **Router optimize:** on the Signal tab, the Optimize button checks the connection again and lists router settings worth changing, with exact values to copy (channel, channel width, DNS, IPv6, security, firmware) and a button that opens the router's admin page. It also explains IPv4, IPv6 and connection types. The app never logs in to the router or changes it.
- **Router detection:** the router's maker and model are shown when the router reports them. TP-Link routers get TP-Link menu paths in the advice.

## Earlier in 0.8.1: clearer results and an ISP decision helper

- **Home:** the Download, Upload, Ping and Jitter results take far less space and are coloured by how good they are.
- **Nearby:** access points show signal bars, band and channel tags, counts per band, a Signal / Channel / Name sort, your own network pinned on top, and a Show all button for long lists.
- **ISP:** a new Compare and choose card ranks your current ISP, other ISPs you have tested and plans you add by hand (monthly price, plan speed, rating). It looks at speed, cost per Mbps, ping, steadiness and rating, takes an optional monthly budget, and suggests the best fit with how it differs from your current ISP. A button opens a map search for ISPs near you. Prices and ratings are only what you enter, and everything stays on this device.

## Earlier in 0.8.0: a new look and deeper diagnostics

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
