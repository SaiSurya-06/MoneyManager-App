# Gate 1C-B profile database manager

`ProfileDatabaseManager.withDatabase` requires an opaque `AuthorizedProfileContext`. It validates UUID membership, session generation, expiry and non-pending state before creating or opening `profiles/<uuid>/finance.db`. It captures one SQLite connection and runs the supplied action in a transaction. Revocation before commit rolls back the action. The connection always closes in `finally`. A failed open propagates an error; no legacy path exists in this manager. Fresh files use schema 21 with independently seeded categories and no `user_profile` table. Future profile-schema upgrades fail closed until reviewed.

The manager is an internal foundation only. Existing DAOs still use `AppDatabase.instance`; Gate 1C-C must inject this manager or a lease into every financial access path before activation.
