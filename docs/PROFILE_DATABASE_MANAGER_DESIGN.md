# Gate 1C-B profile database manager

`ProfileDatabaseManager` requires an opaque `AuthorizedProfileContext`. It checks UUID membership, generation, idle deadline and ledger state (`empty` or `active`) before opening `profiles/<uuid>/finance.db`. `migrationPending`, `revoked`, unknown and failed-open states fail closed. It rechecks ledger state after initialization and before a write commits. A failed open never installs a connection and never falls back to `money_manager.db`.

The manager serializes connection transitions, opens once for concurrent callers, reuses one active connection, and counts operation leases. Switch/logout/observed idle expiry signal closure; closure waits for leases to drain, then closes the old profile before opening another. A write runs inside its own SQLite transaction and rolls back if authorization is revoked before commit. Reads use a restricted query lease without a write transaction, and their results are rejected if stale. `withDatabase` remains a compatibility alias for `withWrite` inside the disabled foundation. Fresh files use schema 21 with independent categories and no `user_profile` table. Profile schema upgrades fail closed pending review.

The manager is an internal foundation only. Existing DAOs still use `AppDatabase.instance`; Gate 1C-C must inject this manager or a lease into every financial access path before activation.
