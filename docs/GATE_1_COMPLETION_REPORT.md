# Gate 1 completion report

- Implemented explicit category removal, compact calendar currency and budget recovery on the Build 117 baseline.
- Analysis passed. The final Flutter suite passed 189 tests, including 21 added tests. The Partner snapshot Node suite passed all 3 tests.
- Three Flutter tests reproduced baseline failures. Per-profile isolation and production-signed Android upgrade verification remain blocked.
- **NO-GO** for Gate 2 or release promotion.
- Owner action is to complete the Android UAT checklist and define how historical ledger rows should be owned by profiles.

| ID | Status | Evidence |
| --- | --- | --- |
| BUG-001 | BLOCKED | The exact Shopping/Food regression, archive/restore, explicit reassignment, cancellation, reconciliation and schema rollback pass. Shared legacy financial tables block per-profile isolation. See the category fix report. |
| BUG-002 | PASS | The original formatter returned ₹1.3T. The replacement returned ₹1.3K. Four formatter tests and two calendar widget tests passed. |
| MM-001 | PASS | Five engine tests and the overview and help checks passed. Recovery uses the first positive balance and stays within the selected month. |
| REGRESSION | FAIL | 189 passed, 3 failed and 0 skipped. All three failures also occurred on the baseline. |
| ANDROID | BLOCKED | ARM64 debug APK verified. Signed upgrade and Android manual UAT require the matching signer and a test device. |

## Revisions

- Branch `feature/adaptive-money-intelligence`.
- Starting commit `be70fbfc45d7d13569a9aa27925b38397e986bed`.
- Final code commit `25bcd75`.
- Audit `c903bb7`. Category removal `3c7c09e`. Compact currency `835a963`. Recovery `756fe38`. Ledger display scale and split amount review `25bcd75`.

## Database, reconciliation and privacy

Schema 20 adds two flags and a partial unique index to the category table. Existing rows start active and retain their IDs. The v17 upgrade fixture verified rollback and a successful retry. There are no new package dependencies, external services, signing changes or financial-data transmission.

The reconciliation test verified 3 transaction rows, a bank balance of 387,655 paise, a credit-card balance of −12,345 paise, net worth of 375,310 paise, and a credit-card liability of 12,345 paise, all unchanged across an explicit category move. Amounts, identifiers, linkage, account assignments, dates and transaction metadata were identical across the move. Backup tests passed for SQLite and JSON. Older incorrect category assignments require independent backup evidence before any recovery work.

## Test, build and performance evidence

See `AUTOMATED_TEST_REPORT.md` for commands, the 168/3/0 baseline and 189/3/0 candidate counts, failure names, targeted test counts and timed local probes. Full Flutter analysis had no issues. Device performance was not tested.

The debug build used Flutter 3.27.4, Corretto 17.0.21.1, Gradle 8.10.2, Android SDK 34 and NDK 27.0.12077973. The workspace trust store supported dependency downloads. The NDK and app intermediates were staged in temporary memory-backed storage for the successful retry. Repository Android configuration and dependency versions were unchanged.

- **ARM64 debug build PASS.** `build/app/outputs/flutter-apk/app-debug.apk` is 89,696,148 bytes. Android build tools verified `com.example.money_manager.debug`, versionCode 118, versionName 1.1.3, APK SHA-256 `732c7aae5db608f7113d4084d04f230e097647afe931d7d1ad5e8d38c9e36b08` and debug certificate SHA-256 `0c652fa91e331ecdca316e97b8557c4b6d3f0fa6997c0b6759aac766b15ec409`. Gradle reported 155.6 s for assembleDebug.

The manual UAT checklist gives the separate debug and signed upgrade procedures, seeded cases and reconciliation record. The debug package uses the existing `.debug` suffix. Production upgrade verification needs the existing app ID, matching signer and a higher version code than Build 117.

## Known limitations and deviations

- The baseline suite was retried on an independent unchanged checkout after resolving the host SQLite loader issue. The baseline audit was committed before feature edits and filled in with the retried counts.
- Build 117 and schema 19 superseded the Build 96 and schema 17 baseline stated in the brief.
- Account, category, transaction, budget and template tables have no profile owners. Adding ownership would require a historical mapping decision and a broader approved migration.
- Money Map has no standalone category-reference table, and no persisted category-rule table exists. The dialog counts the relevant budget, template, split and hierarchy records.
- At 200% text, the existing narrow-screen agenda supplies the exact amount. The compact grid is checked at normal text scale.
- The brief's crore cutoff takes precedence over general lakh rounding near the threshold. Existing non-INR formatting still uses Intl.
- Full device UAT, upgrade and every historical report view remain unverified.

## Changed files

### Added

- `ANDROID_MANUAL_UAT_CHECKLIST.md`
- `AUTOMATED_TEST_REPORT.md`
- `CATEGORY_DELETION_FIX_REPORT.md`
- `CATEGORY_DELETION_ROOT_CAUSE_REPORT.md`
- `IMPLEMENTATION_MASTER_PLAN.md`
- `IMPLEMENTATION_RISK_REGISTER.md`
- `MONEY_MAP_ENHANCEMENT_REPORT.md`
- `REPOSITORY_BASELINE_AUDIT.md`
- `docs/GATE_1_COMPLETION_REPORT.md`
- `docs/IMPLEMENTATION_TRACKER.md`
- `lib/pages/categories/category_removal_dialog.dart`
- `test/unit/budget_recovery_test.dart`
- `test/unit/category_deletion_test.dart`
- `test/unit/compact_currency_test.dart`
- `test/widget/calendar_compact_test.dart`
- `test/widget/category_removal_dialog_test.dart`

### Updated

- `FINANCIAL_DATA_INTEGRITY_REPORT.md`
- `MONEY_MAP_USER_GUIDE.md`
- `docs/IMPLEMENTATION_TRACKER.md`
- `lib/core/analytics/daily_budget_calculator.dart`
- `lib/core/backup/backup_service.dart`
- `lib/core/database/daos/category_dao.dart`
- `lib/core/database/daos/transaction_dao.dart`
- `lib/core/database/database.dart`
- `lib/core/utils/currency_formatter.dart`
- `lib/models/category.dart`
- `lib/models/category.freezed.dart`
- `lib/models/category.g.dart`
- `lib/pages/budgets/budgets_page.dart`
- `lib/pages/budgets/widgets/daily_spending_calendar.dart`
- `lib/pages/budgets/widgets/financial_info.dart`
- `lib/pages/budgets/widgets/money_map_overview.dart`
- `lib/pages/categories/categories_page.dart`
- `lib/pages/categories/category_form.dart`
- `lib/pages/transactions/bulk_transaction_screen.dart`
- `lib/pages/transactions/transaction_form.dart`
- `lib/providers/categories_provider.dart`
- `test/unit/account_archiving_test.dart`
- `test/widget/money_map_overview_test.dart`
