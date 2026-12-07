# Application performance architecture audit

Entry point: `lib/main.dart` installs error hooks, creates Riverpod `ProviderScope`, draws `MoneyManagerApp`, then initializes notification scheduling after the first frame. `lib/app.dart` owns GoRouter, auth redirect, theme selection, and post-auth monthly report catch-up. `AuthNotifier` loads profiles from SQLite and checks biometric capability. `AppDatabase` owns one sqflite connection and guards concurrent opens; schema 21 adds only a date index.

The ledger uses `TransactionsNotifier`, which loads full history, posts due recurring entries, projects future recurrences, and applies UI filters. Dashboard and analytics watch broad account, transaction, category, and budget state. Budget/Money Map uses `BudgetsNotifier`, `monthlyBudgetSummaryProvider`, and `DailySpendingCalculator`. Card billing derives from account and transaction state. Partner Sharing synchronization and snapshot logic remain independent of the performance edits.

| Path | Observed source-level cost | Action / limit |
| --- | --- | --- |
| Login | PIN screen blocked by optional biometric capability query | Publish secure auth state after profile load; resolve optional capability later |
| Ledger rebuild | Full filter and sort during every `TransactionsPage.build` | State-keyed bounded cache; list still invalidates on changes |
| Budget month | Repeated `strftime` over ledger rows | Half-open date range and date index |
| Navigation | GoRouter builds destination and providers can start I/O | Keep loading states; device transition timing still required |
| Background work | Recurrence posting, notifications, report catch-up | Trace before scheduling changes; financial correctness takes priority |
| Rendering | Lazy ledger list exists; several nested `shrinkWrap` lists and charts remain | No speculative repaint/layout changes without frame traces |

No screen is retained permanently or financial cache added. See `RIVERPOD_OPTIMIZATION_REPORT.md`, `DATABASE_QUERY_OPTIMIZATION_REPORT.md`, and `MEMORY_RESOURCE_AUDIT.md`.
