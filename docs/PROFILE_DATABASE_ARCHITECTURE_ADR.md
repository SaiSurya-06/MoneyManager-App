# ADR 1C-001 — financial database isolation

**Decision proposed for Gate 1C-B approval:** separate SQLite financial database per immutable profile UUID, plus an application registry. SQLite remains authoritative; no vector extension or models in this gate.

## Alternatives against the current source

| Criterion | Separate profile files | One database with row ownership |
| --- | --- | --- |
| Privacy failure mode | Wrong file selection is the main risk; explicit context and isolated paths can be tested | One missed `WHERE profile_id = ?` in numerous direct SQL callers leaks rows |
| Current DAO conversion | Inject database context into every DAO and replace `AppDatabase.instance` use | Inject owner predicate/compound key into every DAO, query, aggregate, update and delete |
| Existing integer IDs | May overlap safely between files; context must accompany every ID | Need composite identity and FK constraints across account, category, transaction and dependent tables |
| Historical ownership | Still needs explicit whole-ledger or graph assignment | Same unresolved historical owner; adding a column cannot infer it |
| Financial transactions | Atomic within each owner's SQLite file | Atomic in one file, but every operation must enforce owner on both sides of transfers |
| Backup/restore | File-level snapshots and destination checks are natural; registry and external reports need coordinated metadata | Filter every table, including direct/legacy backup paths; a full-file restore can overwrite all profiles |
| Performance | Open one authenticated file; v21 date index remains per file | Larger global indexes need owner prefixes; all-profile data grows in one file |
| Switching/lifecycle | Requires lease/barrier and careful close/restore | Simpler connection lifecycle, but cached rows and SQL authorization still need reset |
| Partner/intelligence | Separate snapshots and derived stores align with ownership | Each shared/learned row also needs enforced owner and cache keys |

The repository has about 30 source files directly referencing `AppDatabase.instance`, plus global providers and file-based services. Row ownership would require every financial query and every foreign-key path to be audited forever. Separate files reduce the blast radius of a missed query, while still requiring explicit authorization at context creation and no global database fallback. This is a security and maintainability choice, not a line-count choice.

## Schema and storage proposal

- `profile_registry.db`: UUID primary key, display metadata, verifier reference/hash metadata, legacy integer-ID mapping, lifecycle state, migration journal, backup policy. No ledger, balance, report content, partner snapshot or learned state. Store secure-storage salts/credential material under UUID-scoped keys; no raw PIN anywhere.
- `profiles/<uuid>/finance.db`: fresh profile-local schema based on current schema 21 financial tables and indexes, but without `user_profile` authentication rows. Preserve integer paise columns and SQLite transactions. `diagnostic_profile.user_profile_id` and `monthly_report_catalog.profile_id` must be reworked as local identity or UUID-scoped metadata; never keep another profile's verifier in this file. Version the registry and financial schemas independently.
- Reports, partner state, backup staging and future derived intelligence use UUID-scoped directories or explicit profile metadata. Resolve paths only from validated registry UUIDs, never user-provided names or backup filenames.
- Existing `money_manager.db` stays as a legacy read source during approved migration. Its normal financial DAO entry point must be disabled while ownership is pending.

## Consequences and acceptance

Costs: database manager, a broad DAO/direct-SQL refactor, profile switch lifecycle, cross-file migration journal, scoped backup and sharing, and many isolation tests. Existing singleton utilities (`AppDatabase`, `BackupService`, `MonthlyPdfReportService`, notifications and partner sync) cannot simply have a mutable active path added. A per-profile file is not by itself an authorization boundary: only the session capability can open it.

Accept the ADR for Gate 1C-B only after agreeing to the pending-ledger UX, PIN/biometric policy and legacy retention policy in `PROFILE_IMPLEMENTATION_ROADMAP.md`. Revisit only if a demonstrated platform or product constraint makes separate files infeasible; no such blocker appeared in the current source audit.
