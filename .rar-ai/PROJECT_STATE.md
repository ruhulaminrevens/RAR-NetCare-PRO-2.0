# Project checkpoint — RAR NetCare PRO
- Status: REVIEW (1.1.0 is released; 1.2.0 is in PR #27, see `.rar-ai/tasks/NC-102.md`, which replaces the 1.1.0 details below)
- Updated UTC: 2026-12-29
- Repository / default branch: ruhulaminrevens/RAR-NetCare-PRO-2.0 / main
- Task ID / owner / scope: NC-101 / Ruhul / Wi-Fi Safety for free and open Wi-Fi (see `.rar-ai/tasks/NC-101.md`)
- Work branch / PR / issue: ai/netcare-wifi-safety / see the 1.1.0 draft PR
- Base SHA / observed work SHA: 75a6875 (v1.0.0 on main) / see PR head
- Local dirty status / observed remote head: clean after push
- Current objective: Wi-Fi Safety check, free WARP and encrypted DNS links, safe-use tips (1.1.0)

## Completed / verified
- 0.8.0 to 0.9.5 released as GitHub prereleases (Android AAB and APK, Windows installer and zip, Linux endpoint, SHA256SUMS).
- One design system across all pages; History summary, trend, filter and CSV; grouped Settings.
- 1.0.0 published as a normal GitHub release (PR #25).
## Pending / dependencies
- Owner review of screenshots and the PR; then "Merge ও release".
- Play Console upload of the AAB and the production rollout are the owner's to do.
- An in-app VPN would need a server (for example WireGuard on a free cloud instance); not in scope until the owner decides.
## Tests and evidence
- 2026-12-16 11:00 UTC, Flutter 3.50.1, Linux: `flutter analyze` clean, `flutter test` 136 passed. CI on the PR covers Android, Windows and Linux builds and smoke tests.
## Production / rollback
- Merging to main runs the release workflow, which publishes v1.1.0 as a normal GitHub release with signed packages. Rollback: revert the merge commit and publish a follow-up version; the owner can delete the GitHub release.
## Blockers / risks
- None known. Accessibility (CRAFT-05) has not been checked on a device.
## Next safe action
- Wait for the owner's decision on the PR. Do not merge without "Merge ও release".
## Handoff
- READY once the branch is pushed; details in the task record.
