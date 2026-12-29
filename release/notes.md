## 1.2.0: Google sign-in on PC, and a meter that survives restarts

- **Sign in with Google on Windows:** choose Sign in with Google, finish in your browser, then come back to the app.
- **The speed meter survives a restart:** on Windows it now starts by itself in the tray when the PC starts, without opening a window. Turn this off in Settings › Live speed meter › Start with Windows.
- **Android meter:** if the phone stopped the meter, opening the app brings it back. Some phones block apps from starting after a restart; a new row in Settings opens the page where you allow it.
- **One copy at a time:** opening the app while it runs in the tray shows the running one.

## Earlier in 1.1.0: Wi-Fi Safety for free and open Wi-Fi

- **Wi-Fi Safety check:** a new page, opened from Home › Jump to › Wi-Fi Safety, checks the Wi-Fi you are on and says Safe, Use with care or At risk. It looks at the Wi-Fi's encryption (Open, WEP, WPA, WPA2, WPA3), whether a login page (captive portal) is in the way, whether the network rewrites DNS answers, whether a secure site's certificate checks out, and whether a VPN, Cloudflare WARP or Private DNS is on.
- **Free protection, one tap away:** the page links to Cloudflare's free 1.1.1.1 + WARP app (Play Store on Android, Cloudflare's download page on Windows), shows how to turn on free encrypted DNS (one.one.one.one) with a button to the right setting, and opens Wi-Fi settings so you can turn off auto-connect and Forget a network.
- **Free antivirus with a Wi-Fi scan:** links to Avast Mobile Security and AVG AntiVirus Free on Google Play, and on Windows to Windows Security and Avast Free Antivirus. These scan for weak spots; the VPN is what encrypts your traffic.
- **Safe-use tips:** seven short rules for public Wi-Fi, from keeping a VPN on to logging out and forgetting the network.
- **Private:** the check runs on the device. It only opens three public test pages (a Google connectivity check, a made-up name lookup and Cloudflare's trace page) and sends nothing about you.

## Earlier in 1.0.0: the first full release

- **One look across the app:** every page now uses the same cards, headings, spacing, text sizes and icon sizes. Card titles sit in one place with one icon size, numbers line up, and pages keep the same width on a wide PC screen.
- **Clear empty and error states:** pages with nothing to show yet, such as Nearby without a Wi-Fi adapter, Route trace and CDN before a check, or ISP before a speed test, now say what to do next instead of showing a blank space.
- **Log in or register on PC and phone:** make a NetCare PRO account with your email and a password, or sign in with Google on Android. Tap the account icon in the top bar, or Settings › Account and backup. A new account gets an email to confirm the address, and Forgot password sends a reset link.
- **Records in the menu, backed up for you:** History is now Records, with its own place in the menu. When you're logged in, each new speed test is backed up to your account by itself, and Records shows whether your tests are only on this device or backed up. Public IP addresses are not backed up.
- **Even tiles and tidy buttons:** the "What this speed handles" tiles are now all the same size, buttons share one height, and on a wide PC screen buttons keep a sensible width instead of stretching across the page. On Route trace the address box and the Trace button sit on one line.
- **ISP suggestions for your city:** the ISP page now suggests well-known providers in Bangladesh to compare, such as Link3, Carnival or Dot Internet, under a heading with your city (from your IP). Tap one to add it with its price and speed, and the ISP name box suggests names as you type. The list is inside the app, so nothing is sent anywhere, and the map button now searches providers in your city. Check with a provider that they serve your area.
- **Device information on Home:** a new card at the bottom of Home shows this phone or PC: name, model, operating system and build, RAM and storage use, CPU with cores, threads, clock and cache, running processes (Windows and Linux), GPU (Windows), battery, screen, up time, and your Wi-Fi version (for example Wi-Fi 6, 802.11ax) with what the adapter supports. It is read on the device only and never sent anywhere.
- **Recent tests next to the speed test:** on laptops and PCs, the space under the speed gauge now shows your last three tests with a link to all records.
- **Turn on Wi-Fi from Nearby:** when no Wi-Fi adapter is working, Nearby now has a button that opens your Wi-Fi or network settings, and a Check again button.
- **History you can use:** History now opens with a summary of your tests (average and best download, average upload, typical ping) and a download trend line. You can filter by connection type, copy every test as CSV for a spreadsheet (your public IP is left out), and clearing history now asks first.
- **Settings in groups:** General, Testing, Account and backup, App, and About and privacy, with links to the privacy policy and these release notes.
- **Tidier top bar:** the app name stays in the top bar on every page, and the page's own heading shows its title once.

## Earlier in 0.9.5: a new Home page with live health at a glance

- **Network health score:** Home now opens with a score out of 100 in a glowing ring, graded Excellent, Good, Fair or Poor. It weighs live ping, jitter, packet loss, the router's answer time and DNS.
- **What's wrong, in one line:** under the score, one sentence names the biggest problem, for example a slow router or lost packets, or says everything looks fine.
- **Live tiles:** ping (with a small live graph), jitter, packet loss, router and DNS update every 2 seconds while Home is open, with green, amber or red for good, fair or poor. Tap any tile to open the live latency tracker. The live ping stops while another tab is open or the app is in the background.
- **About your connection:** short notes on what your connection is, such as a shared IP (CGNAT), a public IP, Tailscale, a VPN, mobile data, and whether you have IPv6. Tap one to read what it means for you.
- **Shortcuts with details:** Signal, Nearby, Live latency and ISP are now cards that show a live detail, such as your connection type or your provider's name.
- **Wide screens:** on a PC, the public IP card and the network snapshot sit side by side.

## Earlier in 0.9.4: where the problem is, in plain words

- **Where the problem is:** the Tracker's live check and saved full check now end with a short answer in plain words. It compares your router, two fast reference servers (Cloudflare and Google DNS) and the sites you use, then says whether a slowdown is in your Wi-Fi or router, on the whole line (weak signal or a busy tower on mobile data, the ISP's line on Wi-Fi), on one route only, or in DNS.
- **One slow route, said clearly:** when Cloudflare answers in 13 ms but Google and YouTube take 270 ms, the app now says your connection is fine and only the route to Google and YouTube is slow, instead of blaming your signal.
- **New default checks:** Google DNS and YouTube join the default list, so the comparison works out of the box. You can still change the list with Edit targets.
- **Phone memory and storage:** on Android the check notes when the phone is short of memory or has under 1 GB of free storage, since both make apps feel slow on a good connection. Free storage shows as a tag beside available RAM.
- **Ping rise under load:** the speed test's facts now show how much ping grows while a download or upload is running, with a plain line on whether calls and games will stay smooth. Nothing extra is downloaded for this.
- **Copy report** now includes these lines.

## Earlier in 0.9.3: colourful taskbar speed, ping and packet loss

- **Windows taskbar:** the speed beside ^ is now in colour: download ↓ in teal, upload ↑ in violet. Beside it the ping and packet loss show too, green when good, amber when fair and red when poor.
- **Windows mini panel:** clicking the speed opens the small panel, which now has **Ping** and **Packet loss** cards under download and upload.
- **Android notification:** shows ping and loss under the speed, for example "Ping 23 ms · Loss 0% · Today 256 KB", with Wi-Fi or mobile data in the header.
- **How it's measured:** every few seconds the app times one small connection to Cloudflare's 1.1.1.1 (or Google's 8.8.8.8 if that one is blocked), about 1 KB a minute. Loss is the share of the last 20 tries that got no answer. On Android it runs only while the screen is on.
- **Lighter on the PC and phone:** the taskbar text is redrawn only when something on it changes, the phone notification is re-posted only when its text changes, and a slow second can no longer stack up meter updates.

## Earlier in 0.9.2: speed on the taskbar and a sturdier update check

- **Windows:** the download ↓ and upload ↑ speed now show as text on the taskbar, just left of the show-hidden-icons arrow (^). Click it for the small panel, or right-click for the menu. It hides during full-screen videos and games, and Settings › Live speed meter can turn it off.
- **Windows tray icon:** it no longer changes while you hold the mouse button, so you can drag it out of the hidden icons onto the taskbar.
- **Update check:** it waits longer on slow connections and tries once more. When GitHub's API refuses (it allows 60 checks an hour for each internet address, which many homes can share), the app reads GitHub's public releases feed instead.

## Earlier in 0.9.1: updates through Google Play

- **Google Play copies** now update through Google Play itself. When a new version is on Play, the update screen opens when you start the app, and Settings has an **Update from Google Play** button. Turning off automatic update checks in Settings stops the screen from opening by itself.
- Copies from Google Play no longer check GitHub for updates. Copies downloaded from GitHub, and the Windows app, check GitHub as before.

## Earlier in 0.9.0: live speed meter and an optional account

- **Live speed meter on Android:** turn it on in Settings and the notification panel shows your download and upload speed, whether you are online, and how much data you used today. The status bar shows the current speed. Turn it off from Settings or from the notification. Android 13 and newer ask to allow notifications first.
- **Live speed meter on Windows:** the app puts a speed icon in the taskbar's hidden icons (^). Click it for a small panel with download, upload, connection status and today's total. Closing the window can keep the meter running in the tray; you can switch that off in Settings.
- **Optional account (Android):** sign in with Google to back up your speed test history and get it back on a new phone. IP addresses, router addresses, Wi-Fi names and device lists are never uploaded. **Delete account** in Settings removes the backup and the account at once.
- Privacy policy and account deletion pages for the Play Store are in the `docs` folder.

## Earlier in 0.8.3: fixes and a tidier layout on every screen

- **Signal (Android):** the Router optimize card no longer shows a grey error box under it.
- **Windows:** the window can't be made so narrow that text breaks one letter per line (it stops at 420 × 640).
- **Home:** on a wide screen the speed results sit in a 2 × 2 grid beside the gauge, with a new **What this speed handles** card: browsing, HD and 4K video, video calls, gaming and large uploads, each rated good, fair or not enough, plus how long a 1 GB file takes.
- **Home IP card:** a short grid with your public IP, provider, IP type, ASN, location and IP version, without the repeated ISP details.
- **Tracker:** each target is a coloured tile with its latest ping and a small trend line, and the latest full check shows its results as tiles.
- **ISP:** the provider and IP cards no longer cut text off. When the router doesn't report its WAN IP, you can type it in the IP card and tap **Check** to learn whether your IP is dedicated or shared.
- **Nearby on Windows:** the Wi-Fi scan now works on Windows computers too, using Windows' own Wi-Fi list. Windows 11 may ask you to allow location access first.
- The Router guide's explanations are left-aligned and easier to read.

## Earlier in 0.8.2: speed in MB/s, dedicated or shared IP, and router tuning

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
