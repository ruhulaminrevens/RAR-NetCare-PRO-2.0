# Changelog

All notable changes to RAR NetCare PRO. Versions follow semantic versioning.
Full user-facing notes for each release are in `release/notes.md`.

## 1.2.0 — Google sign-in on PC

### Added
- Sign in with Google on Windows (browser sign-in, OAuth loopback with PKCE).
  Release builds need the repository variable
  `NETCARE_GOOGLE_DESKTOP_CLIENT_ID` and secret
  `NETCARE_GOOGLE_DESKTOP_CLIENT_SECRET`.
- Start with Windows (on by default with the tray meter): the app starts in the
  tray at sign-in without a window. The switch is in Settings, and an "off" set
  in Windows Settings is kept.
- Android: a shortcut in Settings to the phone's Autostart or battery page.

### Fixed
- The live speed meter did not come back after a PC restart.
- Android: opening the app now restarts a meter that was on but not running.
- Opening the app while it runs in the tray brings it forward instead of
  starting a second copy.

## 1.1.0 — Wi-Fi Safety

### Added
- Wi-Fi Safety page (Home › Jump to): security type, captive portal, DNS
  rewrite, certificate and VPN/WARP/Private DNS checks with a Safe, Use with
  care or At risk verdict. Android reads the security type and Private DNS
  through the app's channel, Windows through netsh and Get-NetAdapter, Linux
  through nmcli and ip.
- Links to free official protection: Cloudflare 1.1.1.1 + WARP, encrypted DNS
  steps, Wi-Fi settings, Avast Mobile Security, AVG AntiVirus Free, Windows
  Security and Avast Free Antivirus.
- Seven safe-use tips for public Wi-Fi.

## 1.0.0 — first full release

### Changed
- One design system across every page: shared tokens for text sizes, spacing,
  radii and icon sizes, and shared card, header, metric, notice and empty-state
  components. See `docs/DESIGN_SYSTEM.md`.
- Settings grouped into General, Testing, Account and backup, App, and About and
  privacy, with links to the privacy policy and release notes.
- The top bar always shows the app name; each page shows its own title once.
- Releases from 1.0.0 on are published as normal releases. Versions below 1.0.0
  and versions with a suffix (for example `1.1.0-beta`) stay prereleases.

### Added
- Email and password log in and registration on every platform (Firebase Auth
  REST, free plan), with email verification and password reset. Google sign-in
  stays on Android.
- Records (formerly History) in the main menu, automatic cloud backup of each
  new test while logged in, and a backup status line.
- ISP page: built-in list of Bangladesh providers as suggestions in the
  compare card and the Add an ISP sheet, offered when the IP is in Bangladesh;
  the map search uses the IP's city.
- Home: Device information card (model, OS, RAM, storage, CPU, cache,
  processes, GPU, battery, screen, up time, Wi-Fi standard) read on the device
  only: Android through the app's channel, Windows through PowerShell and
  netsh, Linux through /proc and /sys.
- Home on wide screens: Recent tests card under the speed gauge.
- Nearby: buttons to open Wi-Fi or network settings and to check again.
- `NcButton` sizing token, `NcActions` button row and fixed-height `NcGrid`
  items.
- History summary (average and best download, average upload, median ping),
  download trend line, connection filter, CSV copy without the public IP, and a
  confirmation before clearing.
- Empty, loading and error states for Nearby, Route trace, CDN, ISP and History.
- Tests for the history summary, CSV export and the History page.

## 0.9.5 and earlier

See `release/notes.md`.
