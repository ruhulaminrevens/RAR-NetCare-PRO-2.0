# Changelog

All notable changes to RAR NetCare PRO. Versions follow semantic versioning.
Full user-facing notes for each release are in `release/notes.md`.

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
