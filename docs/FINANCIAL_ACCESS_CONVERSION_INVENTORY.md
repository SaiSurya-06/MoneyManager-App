# Gate 1C-C financial access conversion inventory

Starting baseline: `1095814` on `feature/independent-financial-profiles`. The production app keeps the independent-profile feature flag off. The internal test shell is not routed from `lib/app.dart`.

## Converted for an authorized UUID context

| Callers | Disposition |
| --- | --- |
| Account, transaction, category, budget, debt/loan, savings-goal, weekly-check-in and diagnostic DAOs | Accept `FinancialDatabaseSource`; scoped callers use `ProfileBoundDatabaseSource`. Legacy default remains for the existing app. |
| Account, transaction, category, budget, debt, savings-goal, analytics, planning, template, Money Intelligence and diagnostic Riverpod providers | Obtain the source from `financialDatabaseSourceProvider` inside `FinancialProfileScope`. Scoped sync queue calls are suppressed. |
| Financial snapshot, health score, monthly report, retriever and investigation services | Accept scoped source. Monthly reports read their own scoped transaction history rather than trusting a caller cache. |
| Analytics, budget form/blueprint, chatbot, transaction form/list and monthly report page paths | Use the provider source in financial queries. |
| `ProfileBoundDatabaseSource` | Captures immutable UUID/session generation. Each read/write reacquires an authorized lease. Unsupported direct database APIs fail closed. |

## Remaining legacy-only or blocked callers

| Caller | Disposition for independent-profile test experience |
| --- | --- |
| `backup_service.dart` (backup, restore, staging and legacy replacement) | Blocked; not exposed by the internal shell. Format redesign and migration belong to later gates. |
| `monthly_pdf_report_service.dart` | Blocked; not exposed by the internal shell. |
| `settings_page.dart` global close/restore paths | Blocked; not exposed by the internal shell. |
| `user_profile_dao.dart` | Legacy app identity/settings only; not used by the internal financial shell. |
| Partner Sharing sync/background queue | Scoped queue calls are no-op; sharing UI and jobs are blocked from the shell. |
| Home widgets, notifications, background financial jobs | Blocked from the shell; require explicit profile routing before activation. |
| `AppDatabase.instance` defaults in converted constructors and provider root | Preserve the current legacy application. A scope override is required for an independent profile. |
| `AppDatabase.instance` in schema creation and balance recalculation | Schema initializer is invoked by the authorized manager; recalculation operates only on the passed transaction executor. |
| Production authentication/router | Legacy path unchanged. UUID PIN and internal test shell exist but are not wired into the normal route. |

No remaining global database caller is intentionally reachable through the internal shell. This is a restricted test surface, not full application isolation. Direct SQLite access elsewhere must be reviewed before the independent experience is activated.
