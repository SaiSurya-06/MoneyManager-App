# Independent backup and restore design

Current `BackupService` snapshots/replaces the whole `money_manager.db`; its JSON serializer includes `user_profile` rows and `pin_hash`. SQLite exports also contain those verifier rows. The restore path retains device-local profile rows while replacing shared financial tables and remaps diagnostic ownership partly by name/ID. Google Drive uses global file names in `appDataFolder`; CSV/JSON/Excel share temporary exports with no owner metadata. These paths cannot be reused unchanged for independent ledgers.

## New profile backup envelope

Every export requires an authorized UUID-bound context and captures only that profile's finance DB plus selected scoped reports/preferences. A signed/versioned manifest records format/schema version, source profile UUID as metadata (not authorization), creation time, checksums, financial counts, report manifest, and optional encryption parameters. Authentication secrets, PIN verifier/salt, lockout state, registry rows, Partner Sharing room credentials and another owner's data are **excluded** from ordinary financial exports. Display/backup filenames may include a friendly label, but destination selection never trusts them. Raw CSV/JSON export remains an explicit user action with a privacy warning; an encrypted portable-backup format should be decided before cloud automation.

Google Drive objects use UUID-scoped app-data names/metadata rather than a single global name. Legacy Drive backups remain discoverable but are identified as *legacy shared-ledger* sources and cannot auto-restore to any owner. Upload/download uses a profile-bound lease and cancellation token; a switch cannot retarget a completed download to the new profile.

## Restore flow

1. Authenticate destination profile; display source manifest and destination UUID/name, impact counts and replacement/merge policy. Require explicit confirmation. No silent merge, including same-named profiles.
2. Verify checksum/format/schema and safe path handling. Stage into the selected UUID directory; inspect source UUID metadata and financial references. A different source UUID does not grant access and triggers an explicit cross-profile import decision, which is blocked until defined.
3. Reconcile staged rows and reports, quiesce destination leases, retain an owner-specific safety snapshot, atomically replace only that profile file, reopen/verify, invalidate provider/report/intelligence caches and refresh scoped notifications/widget state.
4. On interruption, use the restore journal to retain either the original valid destination or the fully verified replacement. Never overwrite `money_manager.db` or another UUID directory. Keep a recoverable copy according to policy.

New-profile restore and legacy-shared-ledger restore require separate confirmation and ownership review; an incompatible or corrupt backup fails closed. Tests cover original/new/cross-profile/legacy sources, stale metadata, wrong PIN, interrupted swap, Drive name collision, zero-paise reconciliation and no exported verifier. The current JSON/SQLite verifier exposure is a **known design blocker** for independent profile exports; it must be fixed before Gate 1C-E acceptance.
