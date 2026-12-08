# Gate 1C-A privacy and security report

**Scope:** source audit and proposed controls. No security fix or financial migration was deployed in Gate 1C-A.

## Confirmed boundaries and gaps

1. All financial profiles currently share one `money_manager.db`; a PIN unlocks the UI but not a profile-owned ledger. `AppDatabase.instance` is reachable by many DAOs and direct SQL callers. Until conversion, an apparently independent profile UI would be misleading.
2. `UserProfile.id` is a device-local integer. It is not a stable cross-restore ownership identifier. The existing biometric call authenticates an enrolled device user, not a specific financial profile; an async result must be bound to the selected profile/generation.
3. `BackupService._serializeJson()` exports `user_profile` rows including `pin_hash`. A full SQLite export also contains these verifiers. Secure-storage salts remain device-local, but ordinary financial exports must exclude auth material after the refactor. Existing copies require a retention/rotation review, not silent deletion.
4. Partner room state is in one global JSON file and its secure-storage key lacks a profile UUID. Monthly report filenames use legacy integer IDs while report data comes from the shared ledger. The Android widget and locale/guide files are device-global. Switching profiles must blank or scope these surfaces.
5. Settings currently deletes the entire `money_manager.db` after the selected PIN. This cannot become a per-profile deletion implementation. Full-device wipe and single-profile deletion need distinct confirmation paths.
6. Separate database files improve isolation against accidental SQL leakage but do not encrypt financial data at rest, guarantee forensic secure erase, or stop a rooted/device-backup attacker. These require a separate threat model and product decision.

## Required controls

Fail closed while legacy ownership is unresolved; never show old ledger data as a new owner's data. Bind all SQL and background work to an unforgeable authorized UUID/session context. Clear financial provider caches, reports, widget values and partner snapshots on switch. Require per-profile PIN for cross-profile entry and use biometrics only under a narrowly bound re-unlock policy. Validate canonical paths and report/backup checksums. Exclude credentials from finance exports. Store no raw PIN. Use least-privilege sharing and explicit destination confirmation for restore/delete. Do not log financial payloads or verifier data.

Before Gate 1C-B approval, decide the PIN/biometric policy, legacy-pending access and verifier rekey approach. Before Gate 1C-E acceptance, complete export/restore and Partner Sharing privacy tests. No production release or Gate 2 work is recommended while these gaps remain.
