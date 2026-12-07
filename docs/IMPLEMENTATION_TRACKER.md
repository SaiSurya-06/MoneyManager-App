# Implementation tracker

Gate 1 only. Gates 2–7 require explicit approval.

| ID | Requirement | Status | Evidence |
| --- | --- | --- | --- |
| BASELINE | Verify current production source and toolchain | PASS | Repository baseline audit |
| BUG-001 | Explicit category removal and historical preservation | NOT TESTED | Link regression and reconciliation results here |
| BUG-002 | Compact calendar currency and accessibility | NOT TESTED | Link unit and calendar widget results here |
| MM-001 | Negative Money Map recovery | NOT TESTED | Link projection and UI results here |
| ANDROID | Debug candidate and device UAT | NOT TESTED | Record build artifacts and device evidence here |

## Assumptions and decisions

- Start from the clean Build 117 release-promotion commit to preserve the latest production changes.
- Treat categories and financial rows as belonging to the existing shared local ledger. Verify the explicit profile-isolation criterion separately.
- Keep the existing golden reference intact. The repository documents a host renderer mismatch.

## Open blockers

- Category-level profile isolation is unavailable under the current ledger schema.
- Android SDK and device verification are pending.

## Resume here

Reproduce the Shopping/Food case and compact calendar string against the starting commit, then implement and verify the three Gate 1 requirements.
