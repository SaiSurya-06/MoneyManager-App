# Gate 1C-B isolation checks

The synthetic test creates two UUID profiles and two SQLite files. Each file independently receives account ID 1 and transaction ID 1; B initially sees no A rows. B-only category insertion is absent from A. A stale A context fails after B selection. A pending legacy identity receives no file or context. A failed file open never opens `money_manager.db`. The manager checks revocation again before transaction commit.

Result: all seven foundation tests passed. The full repository suite reached 197 passed, 1 failed; the sole failure was the pre-existing `PremiumErrorWidget Golden UI Test` with a 0.29% (1,497 pixel) image difference in this environment. The foundation tests were subsequently rerun after their final edits and passed 7/7.

This is foundation isolation, not application-wide isolation. The app's current DAOs, reports, backups, partner sharing, and widgets still use global paths and remain behind the disabled gate.
