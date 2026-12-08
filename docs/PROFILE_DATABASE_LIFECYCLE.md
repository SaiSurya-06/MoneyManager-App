# Profile database lifecycle design

The current `AppDatabase` owns a static `Database? _database` and always opens `money_manager.db`. `replaceDatabaseFile()` coordinates a global restore. Gate 1C-B must introduce a separate manager; adding a mutable `activeProfileId` to this singleton would allow an operation paused at `await` to resume against another owner's file.

## Proposed API and invariants

```dart
// Contract sketch only; no implementation in Gate 1C-A.
Future<T> withProfileDatabase<T>(
  AuthorizedProfileContext context,
  Future<T> Function(ProfileDatabaseLease lease) work,
);
```

The context is issued by the authorization service, contains immutable UUID and session generation, and cannot be recreated from a string. The manager resolves `profiles/<validated-uuid>/finance.db`, opens only after authorization, applies that file's migrations, and returns a lease bound to the open `Database`. DAO constructors accept the lease or a context-bound repository, not `AppDatabase.instance`. Long-running tasks capture the context at scheduling and never retarget after switch.

The manager holds at most the authenticated profile's open finance connection by default. Opening is single-flight per UUID; close waits for tracked operations. Every write is inside a SQLite transaction in its own file. `revoked` stops new leases; active writes drain or roll back before the old file closes. Reads may finish, but generation checks discard stale results. A failed open or migration leaves the session locked with a recoverable error; it must never fall back to the legacy/global file or another UUID. Avoid eager opening of all profiles.

## Switch sequence

1. Route to a neutral lock screen and increment session generation before any new financial frame.
2. Revoke old context; cancel Partner Sharing polling, report jobs, recurrence scheduling and subscriptions bound to that context. Clear the Android widget or switch it to a privacy-safe placeholder.
3. Reject stale provider results; let old in-flight writes commit/roll back under the old lease. Checkpoint/close old file only after leases drain. Do not hold a UI spinner on unrelated network completion indefinitely; use bounded cancellation and a recoverable busy state.
4. Show destination metadata only. Authenticate destination PIN. Do not prefetch its finance data.
5. Open destination file, verify migrations/authorization, create a new keyed financial `ProviderScope`, load providers, then route to its dashboard. If opening fails, remain locked; no old financial data reappears.

Lifecycle states: `locked`, `authenticated_opening`, `active`, `revoking`, `closed`, `open_failed`, and `legacy_migration_pending`. The migration journal has separate durable states in `MIGRATION_RECOVERY_DESIGN.md`.

## Backup, deletion and recovery

Snapshot and restore receive the context/lease and never derive a destination from the filename. Restore stages a file in the same UUID directory, verifies it, blocks new leases, waits for writes, swaps atomically within the volume and reopens only that owner's file. Registry and report-file changes require an explicit journal because SQLite cannot atomically commit across separate files. Profile deletion requires PIN and explicit confirmation, revokes leases, clears scoped caches/jobs/credentials and only then handles the UUID directory under the user-selected backup retention policy. A full-device wipe remains a separate action.

Performance checks: no all-profile open at startup, no repeated open during navigation, bounded cache per UUID, and measured switch latency/memory on device. Existing ledger memoization, optional biometric loading and v21 date-index behavior must survive the refactor.
