# Profile identity and authorization design

## Existing behavior and risk

`UserProfile.id` is an auto-increment integer in the same file as the ledger. `AuthNotifier` stores a salted PBKDF2-SHA256 verifier in `user_profile.pin_hash` and a salt/lockout state in `FlutterSecureStorage` keyed by integer ID; older verifiers are upgraded on successful PIN entry. Five failed attempts trigger a 30-minute lockout. The selected profile and `AuthStatus` live in a global Riverpod notifier. `authenticateBiometrically()` currently authenticates the device and then marks the selected profile authenticated; it does not bind a biometric to a particular financial owner, nor recheck selection after the asynchronous platform result. `verifyPin()` does check profile/status consistency across awaits. No profile database is gated by these checks today.

## Proposed identity and credential contract

1. Generate one random RFC 4122 UUID for each registry profile. Keep it immutable across rename, restore, device migration and database path changes. Store the existing integer ID only as `legacy_profile_id` for credential and migration lookup. Validate UUID format and registry membership before using it in a path.
2. Keep PIN verifiers and versioned work-factor metadata in the protected registry, never raw PIN. Store salts/lockout data under UUID-scoped secure-storage keys and rekey old integer-ID entries only with a recoverable credential transition. If a secure-storage write fails, do not activate the new credential entry or delete the old one.
3. A successful per-profile PIN verification issues an in-memory, unforgeable `AuthorizedProfileContext` containing UUID, session generation, expiry and a bound database lease factory. UI and services receive it through a scoped provider. A context cannot be constructed from a display name, raw UUID string, backup metadata or current-profile global.
4. Lock/clear the financial subtree on process start, logout, inactivity expiry, background lock and profile switch. The registry selector may show names/avatars only; no balance, transaction or card data before authentication. Failed authentication never opens the financial file. A profile B PIN is required on A→B switch.
5. Device biometrics are not a profile identity. Proposed conservative policy: permit biometric re-unlock only for the *same previously PIN-authorized profile/session* under a chosen timeout, bound to a UUID and request generation. Require that profile's PIN for a new profile, after process death, or after credential change. If the owner requires biometrics as a full substitute for a per-profile PIN, a separate threat-model decision is needed; a device biometric alone cannot distinguish two financial profiles.
6. A new profile's PIN setup must not authenticate or copy any legacy financial ledger. A legacy identity can authenticate into migration-pending mode, with finance context withheld until ownership is confirmed and an approved migration completes.

## Authorization checks

- At `withFinancialContext` entry: verify live session, UUID, generation, expiry, lifecycle state `active`, and requested action. Acquire a lease before opening the file. Recheck at the boundary of deferred work; mutations started under an authorized lease either commit to that same file before switching or roll back.
- Never let a DAO select the file by consulting a mutable current-profile value after an `await`. Local IDs must be paired with the context UUID in API contracts; ID `1` in two profile files is expected.
- Every completed async read carries its captured generation; UI publishes it only if generation and UUID still match. Relocking invalidates report handles, cache keys, notification callbacks, widget values and Partner Sharing timers.
- Audit logs record UUID, operation category and outcome without financial amounts, PINs, backup keys or partner payloads. Do not log credential verifier material.

## Product decisions before Gate 1C-B

- Approve the conservative biometric policy above or define a stricter one.
- Choose idle/background session expiry. Proposed default for review: lock after 5 minutes idle or on process restart; lock on background according to the same grace window. This is not implemented.
- Decide whether existing legacy profile credentials may be carried into the new registry through a staged verifier/salt rekey, or require PIN re-enrollment after legacy PIN verification. Financial ownership is independent of that decision.

Security tests: cross-profile PIN failure, lockout isolation, biometric result arriving after switch, process restart, expired session, renamed profile, stale context use, overlapping integer IDs and secure-storage failure recovery. See `INDEPENDENT_PROFILE_TEST_STRATEGY.md`.
