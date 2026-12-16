# Decision log
Record only approved durable decisions. Include date UTC, ID, decision, rationale, consequences, owner and evidence/PR. Do not erase history; supersede with new entries.

## 2026-12-16 — D-001 — Version 1.0.0 is the first final public release
- Decision: the design-system release ships as 1.0.0. From 1.0.0 the release workflow publishes a normal (not pre-) GitHub release; versions below 1.0.0 or with a `-suffix` stay prereleases.
- Rationale: the owner asked to make the app ready for its first final public release (thread message, 2026-12-16 03:01 UTC).
- Consequences: merging the 1.0.0 PR to main publishes a normal public GitHub release once CI passes. Play Console upload and production rollout stay with the owner.
- Owner: Ruhul. Evidence: the 1.0.0 pull request. Status: proposed until the owner says "Merge ও release".

## 2026-12-16 — D-002 — One design system
- Decision: all screens use the tokens and components in `app/lib/design/`, documented in `docs/DESIGN_SYSTEM.md`.
- Rationale: the owner found the UI inconsistent (mixed card styles, sizes and spacing).
- Consequences: new screens do not set their own padding, radius, font size or icon size.
- Owner: Ruhul. Evidence: the 1.0.0 pull request.
