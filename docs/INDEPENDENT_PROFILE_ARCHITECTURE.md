# Gate 1C-A — independent financial profiles

**Status:** design for review, 8 December 2026. No profile database, financial schema, historical ledger, or production release was changed in this gate.

## Verified baseline and decision

- Branch `feature/independent-financial-profiles` starts at accepted performance commit `41841ab` (Build 119 source). It contains Gate 1 commit `493a2b1` and the performance branch. `main` remains Build 117 at `be70fbf`; published release is `v1.1.3-build117`. Current schema is 21, not the earlier schema 17 or 19.
- Product owner reports Gate 1 functional UAT 31/31 and Build 119 regression/performance UAT 18/18. **PERF-002 is functionally accepted.** Same-device quantitative frame/startup/memory comparisons and a production-signed in-place upgrade remain unverified.
- Product owner chose **independent financial profiles**. This authorizes design only. It does not assign a legacy transaction to any profile.

## Proposed boundary

```text
App registry (profile_registry.db)                     Existing legacy file
  UUID, display name, verifier metadata                 money_manager.db
  legacy integer-ID mapping, lifecycle state            retained, migration-pending
  consent/migration journal; no financial rows          never exposed as an owned ledger
                 │
        PIN-authorized, immutable session capability
                 │
  profiles/<UUID>/finance.db  (one file per owner)
  accounts, categories, ledger, budgets, cards, goals,
  debts, reports metadata, check-ins, local intelligence
                 │
  profiles/<UUID>/reports and scoped partner state
```

The read-only app/model binary may be shared. Financial and learned state must be isolated. A profile UUID is created once using a cryptographically secure random UUID, never derived from display name, email, active position, or the existing integer ID. The old integer ID is retained only as a legacy lookup key in the registry. No profile data is queried until that profile is authenticated. Android's application sandbox alone is **not** encryption against a rooted device or a copied database; stronger at-rest protection is a separate security decision.

## Implementation boundaries

1. Gate 1C-B introduces the registry, immutable `AuthorizedProfileContext`, scoped database manager, new empty profile creation, and a locked legacy-pending experience on synthetic fixtures. No financial ledger migration.
2. Gate 1C-C converts every financial DAO, direct SQL caller, provider, calculation, report, widget, notification and sync task to the injected context. The root financial `ProviderScope` is keyed by UUID and session generation. An authorization guard rejects calls without an active context.
3. Gate 1C-D migrates only after explicit owner confirmation, a verified snapshot, an approved mixed-owner policy where needed, and a separate migration approval. It retains the original file and uses a durable recovery journal.
4. Gate 1C-E scopes sharing, exports/restores, deletion and privacy cleanup. Gate 1C-F verifies device behavior and production upgrade. Gate 2 remains blocked until acceptance.

Detailed decisions and contracts: `PROFILE_DATABASE_ARCHITECTURE_ADR.md`, `PROFILE_AUTHORIZATION_DESIGN.md`, `PROFILE_DATABASE_LIFECYCLE.md`, `LEGACY_DATA_MIGRATION_PLAN.md`, and `PROFILE_IMPLEMENTATION_ROADMAP.md`.

## Non-negotiable invariants

- Every SQL operation and asynchronous result belongs to the UUID and session that started it. A mutable global current-profile variable is never used to choose a database after an `await`.
- A profile switch presents a lock/neutral surface before old provider data can render; writes drain or roll back in the old file, and stale reads cannot publish into the new scope.
- Each financial row is owned by exactly one approved destination. No first-profile assignment, ledger duplication, cross-profile transfer, or silent restore merge.
- Integer minor-unit arithmetic and Gate 1 category/Money Map behavior remain unchanged. Cached calculations and report files are scoped and invalidated by context.
- Legacy `money_manager.db` remains intact until an independently approved retention decision. If ownership is unresolved, the financial UI stays migration-pending.
