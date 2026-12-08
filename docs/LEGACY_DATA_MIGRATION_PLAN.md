# Legacy ledger migration plan — design only

No historical row contains reliable financial owner identity. Existing `money_manager.db` has one shared ledger and a `user_profile` table with authentication rows; neither an integer profile ID nor a single existing profile proves ownership. Gate 1C-A does **not** copy, move, split, alter, or delete financial data. Execution requires Gate 1C-D approval after infrastructure/module isolation reviews.

## Read-only preflight and evidence package

Open the legacy file without exposing it as an active profile ledger. Record schema version, `PRAGMA quick_check`, `foreign_key_check`, journal mode, file/WAL sizes and free storage. Use the established consistent SQLite snapshot procedure, reopen the snapshot and verify its SHA-256 and integrity. Record table counts, primary key sets, orphan checks, minor-unit totals, per-account stored/derived balances, card liabilities, net worth, recurring template/occurrence counts, budget/category dependencies, report paths/checksums, and profile integer IDs. Do not log transaction titles, PIN verifiers or account names in telemetry. A failed preflight leaves the original file and profiles in `legacy_migration_pending`.

The snapshot is a recovery copy, not an ownership decision. It stays in app-private storage with a clear retention policy; do not place verifier-bearing copies in an ordinary financial export or Drive by default.

## Explicit owner selection

| Scenario | Required UX and decision | Allowed execution |
| --- | --- | --- |
| A: one legacy profile | Authenticate its PIN, display counts/totals, ask “Does this entire legacy ledger belong to this profile?” with cancel | Whole-ledger copy only after explicit yes; no single-profile inference |
| B: multiple profiles, one actual owner | Authenticate selecting owner, display same evidence and affected profile list; require explicit whole-ledger owner selection and confirmation | Copy all approved financial rows once into that UUID; other profiles receive independent empty ledgers |
| C: mixed records | Explain that accounts/transfers/splits/cards/budgets may be linked. Present an ownership review based on connected financial components, not isolated transaction rows | **Blocked** until a separately approved mapping/reconciliation design resolves every component; no automatic split |
| D: cancel or uncertain | Keep all finance contexts locked/migration-pending; allow safe revisit, backup and support recovery without rendering the shared ledger as an owner's data | No owner activation or deletion |

For mixed data, model a graph: accounts ↔ source/destination transfers ↔ card payments ↔ transaction parents/splits ↔ recurrence templates/occurrences; categories, budgets, templates, savings, debt, reports and audit rows attach by reference. A graph component with conflicting proposed owners is blocked. A shared category definition may be explicitly copied as a non-financial template with a new local ID only if approved; transaction records are never duplicated. A truly shared account cannot be separated by assigning scattered transactions without a separately specified opening-balance and transfer policy. If unresolved, keep the complete source ledger pending.

## Approved whole-ledger execution sketch

1. Revalidate consent against the exact preflight snapshot fingerprint and chosen UUID; require storage headroom.
2. Create a new staging finance DB from the new financial schema. Copy **only** approved financial tables, preserving IDs and relationships. Exclude all `user_profile` rows, PIN hashes, secure-storage salts and unrelated profile diagnostics; map approved diagnostic/report ownership explicitly. Copy report files into a UUID directory and check their hashes.
3. Run `quick_check`, `foreign_key_check`, count/ID/sum and financial reconciliation against the immutable source snapshot. A nonzero difference blocks activation.
4. Checkpoint/close staging, durably record verified state, atomically rename staging inside the profile directory, and activate registry routing last. No global DAO can view either destination before activation.
5. Retain legacy file and recovery copy under the approved retention policy. Never delete automatically as part of activation. Repeated invocation sees the journal/target fingerprint and does not insert rows again.

An account transfer across two proposed owners is not supported; do not create a cross-profile transfer implicitly. `MIGRATION_RECOVERY_DESIGN.md` defines restart handling and `PROFILE_FINANCIAL_RECONCILIATION_PLAN.md` defines exact acceptance checks.
