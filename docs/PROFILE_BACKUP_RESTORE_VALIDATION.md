# Profile backup and restore validation

Gate 1C-E adds `ProfileBackupService` for authenticated UUID ledgers. It is separate from the existing legacy `BackupService`. It accepts only the captured authorized context, closes the SQLite connection after draining leases, copies the selected UUID file, removes partner snapshots, sync queues, report catalogs, report history and backup metadata from the staged copy, then vacuums and checks integrity and schema. New profile schemas omit `user_profile` and its `pin_hash`; the backup validator rejects a file containing that table.

Portable backups use PBKDF2-HMAC-SHA256 (100,000 iterations), random salt and nonce, and AES-256-GCM with UUID/schema associated data. Restore requires the caller to confirm the destination UUID; a backup for a different UUID or schema fails. The decrypted file is staged and integrity checked before replacement. A rollback file protects an interrupted rename; the manager recovers it on the next file operation. Restore revokes the session to discard provider caches and requires the destination PIN to reopen.

Backup output must use `.mmbackup` and may not be placed inside the profile-ledger directory, including through a resolved parent symlink. The synthetic test rejects an output path under the second profile.

Synthetic test: two profiles with overlapping local IDs, encrypted backup, wrong-destination rejection, transaction deletion and same-UUID restore. The test verifies exact 1,234-paise transaction and balance values and an empty second profile.

Additional tests reject a tampered UUID envelope and recover the original file after a synthetic interruption between renames.

Remaining: the new service has no user-facing backup/restore route. Legacy SQLite/JSON/CSV/Google Drive flows remain legacy-only. Automatic cloud backup must use this authenticated format and a reviewed key-management/user flow before it is enabled for UUID profiles. Cross-device import and destructive destination replacement are not approved by this test.
