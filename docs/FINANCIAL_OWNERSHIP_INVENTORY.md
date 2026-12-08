# Financial ownership and dependency inventory

Audit target: accepted Build 119 source at `41841ab`, SQLite schema 21. `AppDatabase.instance.database` opens one `money_manager.db` and is reachable from DAOs, providers, pages and services. **Today a PIN-authenticated profile selects identity/preferences, not a financial row boundary.** Unless noted, the current owner/authorization column is absent and all profiles can reach the shared table through the same singleton. Target classification `P` means one authenticated profile file; `R` means application registry; `L` means legacy-only pending migration. Every `P` path requires a scoped context, authorization test, migration decision and backup test; table-specific risks are below.

## SQLite table inventory

| Table | Current location/owner | Dependencies and risk | Target; verification |
| --- | --- | --- | --- |
| `user_profile` | Shared DB; `id` integer, PIN verifier and preferences; profile-specific rows | `UserProfileDao`, `AuthNotifier`, diagnostics, backups; `getProfile()` can return first row; JSON export includes `pin_hash` | R; UUID mapping, PIN/salt migration and export exclusion tests |
| `account` | Shared DB; no owner | Transactions, transfers, cards, archive state, net worth, widget; balance/credit liabilities | P; account mutation and zero-paise per-owner reconciliation |
| `category` | Shared DB; no owner | Transaction/budget/template references, hierarchy, archived/Uncategorized flags | P; independent defaults, BUG-001 archive/reassignment tests |
| `transaction_log` | Shared DB; no owner | Account/category IDs, splits (`parent_id`), transfer destination, recurrence template/occurrence, card payments | P; atomic per-file edits, ID overlap, transfer graph and count/sum tests |
| `budget` | Shared DB; no owner | Category/month, Money Map daily allocation/rollover/recovery | P; BUG-002/MM-001 and month independence tests |
| `partner_snapshot` | Shared DB; no owner; legacy table | Encoded received/shared data and partner key; actual current provider also uses a global JSON file | P or retired only after usage audit; no cross-owner snapshot tests |
| `savings_goal` | Shared DB; no owner | Target/current minor units and analytics | P; goal ownership and sum tests |
| `debt_loan` | Shared DB; no owner | Balance/payment minor units and projections | P; debt ownership and reconciliation tests |
| `filter_preset` | Shared DB; no owner | Ledger filter JSON contains local account/category IDs | P; overlapping-ID isolation tests |
| `transaction_template` | Shared DB; no owner | Account/category IDs and recurring quick-add | P; template references and category deletion tests |
| `health_score_history` | Shared DB; no owner | Health analytics, dates | P; history isolation tests |
| `sync_queue` | Shared DB; no owner | Static `AppDatabase.queueSyncAction`, table name/record ID/data | P or remove only after queue behavior review; no cross-profile upload tests |
| `diagnostic_profile` | Shared DB; `user_profile_id` integer | Diagnostic DAO/report; owner field exists but financial snapshot may still read shared ledger | P with UUID-local mapping; profile report and restore tests |
| `intelligence_report_history` | Shared DB; unique month globally | `MoneyIntelligenceNotifier`; report JSON built from shared financial snapshot | P; same-month reports independent, no cross-profile AI state |
| `weekly_checkins` | Shared DB; unique week globally | Weekly check-in DAO, private mood/notes | P; same-week independence tests |
| `planning_meta` | Shared DB; unique month globally | Budget blueprint, Money Map, financial snapshot | P; monthly plan and recovery tests |
| `report_history` | Shared DB; report path/checksum, no owner | PDFs and stale flags; file contents outside DB | P plus UUID-scoped file copy/checksum tests |
| `monthly_report_catalog` | Shared DB; `(profile_id, reporting_month)` key | Paths partly use `profile-<int>` but report calculations query shared financial tables | P with local/UUID path; source-data and path authorization tests |
| `backup_metadata` | Shared DB; global key/value | Backup schema/currency metadata; `createSqliteSnapshot` reads first profile's currency | P for financial metadata; registry separately records source/destination UUID |
| `balance_audit_log` | Shared DB; `account_id` only | Reconciliation history | P; audit IDs and balance preservation tests |
| `migration_audit` | Added during legacy v13 migration, not seeded on fresh schema | Counts/sums/checksums for old migration | L; preserve source evidence, do not misinterpret as owner proof |

SQLite system tables and indexes are not ownership entities. Current global uniqueness of month/week in intelligence, planning and check-ins would mix profiles if the file remained shared.

## Code and external-state inventory

| Component and current access | Current boundary / required change | Main dependency, risk and test |
| --- | --- | --- |
| `main.dart`, `app.dart`, `AuthNotifier`, `UserProfileDao`, login/PIN/settings | One root `ProviderScope`, auth profile integer, global DB; split registry auth from financial context and key financial subtree by UUID/session | PIN, profile switch, stale route/provider and biometric tests |
| `AppDatabase`, migrations v2–v21, `Account/Category/Transaction/Budget` DAOs | Global singleton/connection; inject immutable financial context and version per-profile schema | Atomic transfers, migration upgrade, WAL/close race tests |
| Savings/debt/weekly/diagnostic DAOs | Same singleton; move to owner file | Local ID collisions, history and privacy tests |
| Accounts, transactions, categories, budgets, planning, templates providers and their pages/forms | Global notifier state; route through scoped DAOs and dispose on switch | No stale balance, category, filter, Money Map or widget state |
| Analytics, card billing, health score, `FinancialSnapshotBuilder`, intelligence provider, chatbot/retriever | Broad global ledger reads and derived reports; require context and profile-keyed caches | Net worth/card accuracy, AI and report isolation |
| `MonthlyPdfReportService`, report pages, PDF/CSV/Excel/image exports | Profile integer path partly scoped but source DB shared; use UUID-scoped directory and snapshot, validate canonical path/checksum | Same-month report, path traversal, stale file and export tests |
| `BackupService`, JSON/SQLite/CSV restore, Google Drive | Whole-file singleton snapshot/replace; JSON exports `user_profile` including verifier hash; Drive name lookup is global | Exclude auth secrets, target confirmation, staged restore and cross-owner overwrite tests |
| `PartnerSyncNotifier`, `SnapshotTransport`, `SyncClient`, `partner_snapshot` | One `partner_sync_state.json` and secure-storage key by room only; payload from global providers | UUID-scoped room/credentials/cache; share/revoke/switch tests |
| Notifications, recurrence posting, monthly report catch-up, sync queue | Singleton/background tasks can outlive selection | Context leases and cancel/discard on switch; no duplicate postings or wrong-owner alerts |
| `home_widget` / Android `MoneyWidgetProvider` | Device-global `today_spend`, `today_income` data keys | Blank widget on lock/switch or owner policy; prevent prior-owner amount display |
| Locale file and `budget_guide_seen` file | Device-global files | Decide locale as app-wide or profile preference; guide state should be profile-specific |
| Settings delete/wipe | Deletes `money_manager.db` globally after current PIN | New profile deletion must target one UUID; all-device wipe is separate, stronger action |

The complete list of direct `AppDatabase.instance` callers is searchable with `rg -l 'AppDatabase\.instance' lib`. It includes direct SQL in analytics, transaction/budget forms, chatbot, settings and backup; replacing DAOs alone is insufficient. `PROFILE_IMPLEMENTATION_ROADMAP.md` assigns conversion and test gates.
