# Gate 1C-B registry schema

`profile_registry.db` schema v2 contains `profiles(uuid TEXT PRIMARY KEY, legacy_id INTEGER UNIQUE, name, currency, ledger_state, credential_state, created_at)`. UUID is random RFC 4122 v4 and immutable. `legacy_id` is an identity mapping only; it conveys no ownership of ledger rows. `ledger_state` is `migrationPending`, `empty`, `active`, or `revoked`; Gate B creates only the first two. The registry has no balances, transactions, PIN hash, or report content. Credential envelopes reside under UUID-scoped secure-storage keys. Existing `money_manager.db` and its credentials remain untouched.

The v1→v2 migration rebuilds the registry table inside SQLite upgrade transaction and retains every UUID and legacy ID mapping while adding the revoked state. A synthetic upgrade test verifies preservation.
