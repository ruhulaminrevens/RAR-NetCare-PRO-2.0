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
- History summary (average and best download, average upload, median ping),
  download trend line, connection filter, CSV copy without the public IP, and a
  confirmation before clearing.
- Empty, loading and error states for Nearby, Route trace, CDN, ISP and History.
- Tests for the history summary, CSV export and the History page.

## 0.9.5 and earlier

See `release/notes.md`.
