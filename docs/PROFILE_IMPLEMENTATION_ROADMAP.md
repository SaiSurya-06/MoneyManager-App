# Gate 1C implementation roadmap and decisions

Design estimates are **engineering estimates, not completed work**. One experienced Flutter/SQLite engineer plus security/QA review: B ~2–3 weeks, C ~4–6, D ~3–5, E ~2–4, F ~1–2 plus product-owner device UAT; roughly 12–20 engineering weeks overall. Direct global SQL callers, existing backup replacement and legacy mixed ownership are the largest uncertainty. Re-estimate after B's conversion spike and actual legacy data shape are known.

| Gate | Concrete deliverable and stop point | Entry approval / review |
| --- | --- | --- |
| 1C-A (this branch) | Source inventory, ADR, auth/lifecycle/migration/recovery/sharing/backup/privacy/AI designs, test plan and risks | Product decision for independent profiles is recorded; stop before implementation |
| 1C-B | UUID registry, per-profile file manager, immutable authorized context, new empty profile, safe switch/lock, synthetic isolation tests and migration-pending UI | Explicit approval of ADR, PIN/biometric and pending-ledger UX; technical review before C |
| 1C-C | Convert all DAOs/direct SQL/providers/services/screens, preserve financial calculations and Build 119 optimizations, run cross-profile tests | Approve B technical review; stop before D |
| 1C-D | Approved legacy migration preflight/consent/staging/journal/reconciliation on synthetic and authorized copies | Separate **explicit historical migration approval** and mixed-owner mapping policy; stop for migration UAT |
| 1C-E | UUID-scoped Partner Sharing, backups/restores/Drive, reports, notifications, widget, deletion, privacy tests | Approve D UAT; stop for Android UAT |
| 1C-F | Full regression, same-device profile performance, production-signed in-place upgrade proof and candidate preparation | Approve E UAT; no release publication |

## Proposed UI flow

Registry selector shows profile name/avatar, never balance. Create asks name/currency/PIN; a new profile starts with independent default categories and an empty ledger. Switch immediately hides old finance UI, authenticates the chosen profile, opens its file and then loads its dashboard. Rename leaves UUID/path unchanged. Change PIN requires current PIN and recoverable credential rekey. Settings/backup are scoped to the active profile. Profile deletion requires PIN and explicit display of the target UUID/name, data/backups affected and cancellation; all-device wipe is separate.

Legacy users see **Migration pending** after PIN verification: source fingerprint, record counts and financial totals, whole-ledger ownership choice, or cancel. Mixed owners receive a blocked/review state with connected financial groups and no forced assignment. Progress labels correspond to durable journal states; failure offers retry or support recovery while the original remains. UI must retain light/dark theme, screen-reader labels, 200% text and visible active-profile identity without showing another profile's balance.

## Product decisions for the next approval

1. Confirm the separate-file ADR and that legacy financial data remains locked in migration-pending mode until explicit owner confirmation; may a user create a **new empty** profile before legacy assignment?
2. Confirm cross-profile switching always requires destination PIN. Choose idle/background timeout and whether biometrics may re-unlock only the same PIN-bound profile; proposed default is 5-minute idle and process-restart lock.
3. Choose legacy credential transition: staged verifier/salt rekey after old PIN verification, or require PIN re-enrollment. Existing financial ownership must not be inferred from credential migration.
4. Confirm retention and protection of the original ledger/snapshot after migration, and whether portable/cloud backups must be encrypted by default. Define handling of already exported verifier-bearing legacy backups.
5. For mixed ledgers, authorize a separate mapping design and decide whether shared accounts or cross-owner transfers remain blocked until manually resolved. No mixed-ledger execution is covered by a generic whole-ledger approval.

**Recommendation for Gate 1C-B:** **NO-GO until the owner explicitly accepts this ADR and the decisions above.** Gate 1C-A itself is ready for review; no Gate 1C-B code was started. Gate 2 and production publication remain NO-GO.
