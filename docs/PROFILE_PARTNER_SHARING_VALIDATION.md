# Partner Sharing isolation validation

A scoped `PartnerSyncNotifier` stores its local state under `profiles/<uuid>/partner_sync_state.json` and room secrets under a UUID-and-room secure-storage key. Its outgoing snapshot reads accounts, transactions and categories from scoped DAOs, then applies the existing shared-account and private-transaction filters. It obtains the display name and currency from the authorized registry identity, not a cached legacy identity. The scoped path does not clear the legacy sync queue. Session checks guard payload creation, upload and application of received state; disposed providers stop polling.

The production protocol and server are unchanged. Received partner data remains in `PartnerSyncState`, separate from owned financial transactions. The Node snapshot tests and existing Partner Sharing tests must pass in CI.

Remaining: an in-flight network request cannot be forcibly recalled once transmitted. Two real rooms, host-to-guest and guest-to-host behavior, reconnect after restart, and secure-storage persistence require Android/network integration UAT. The restricted internal shell does not expose Partner Sharing. AI learning remains disabled by project scope, so partner-private data is not fed to it.
