# Gate 1C-B isolation checks

The synthetic test creates two UUID profiles and two SQLite files. Each file independently receives account ID 1 and transaction ID 1; B initially sees no A rows. B-only category insertion is absent from A. A stale A context fails after B selection. A pending legacy identity receives no file or context. A failed file open never opens `money_manager.db`. The manager checks revocation again before transaction commit.

Result: all seventeen foundation tests passed locally. The previous full repository run reached 197 passed, 1 failed; the golden mismatch is reproduced identically at the unchanged starting commit, as recorded in `PROFILE_GOLDEN_TEST_ROOT_CAUSE.md`. A final full-suite and CI run are recorded in the closure and static-analysis reports.

This is foundation isolation, not application-wide isolation. The app's current DAOs, reports, backups, partner sharing, and widgets still use global paths and remain behind the disabled gate.
