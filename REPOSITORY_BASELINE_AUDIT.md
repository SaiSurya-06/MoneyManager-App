# Repository baseline audit

## Revision and tooling

| Check | Evidence |
| --- | --- |
| Initial branch and status | `git status -sb` returned `## main...origin/main` with a clean working tree. |
| Starting commit | `be70fbfc45d7d13569a9aa27925b38397e986bed` promotes the already owner-tested Build 117 release artifact. |
| Current production release | GitHub `releases/latest` returned `v1.1.3-build117`, published 2026-12-03. The tag resolves to `3e5cc7ae3ffe3fcd2e7a41ed7fe21ab2f16a7603`, the merge directly before release promotion. |
| Build 96 tag | `v1.1.2-build96` resolves to `5f652467f344d8af617f7a28e5f7fcb80f37a279`. The active source declares `1.1.3+7` in `pubspec.yaml`. CI supplies its own build number for release artifacts. |
| SQLite | `AppDatabase.schemaVersion` is 19. Build 96 and schema 17 are earlier reference points. |
| Flutter and Dart | `flutter --version` reported Flutter 3.27.4, framework d8a9f9a52e, engine 82bd5b7209 and Dart 3.6.2. This matches `.github/workflows/flutter_ci.yml`. |
| Package resolution | `flutter pub get --enforce-lockfile` returned `Got dependencies!` and kept the lockfile unchanged. |
| Static analysis | `flutter analyze --no-pub --fatal-infos` returned `No issues found! (ran in 51.4s)` after moving analyzer state into the writable workspace. |
| Verification environment | `flutter doctor -v` initially reported no Android SDK or Android Studio. Java 21.0.13 is available locally. CI pins Java 17. |
| Baseline suite | The first host run detected the known premium error golden mismatch and absent `libsqlite3.so`. After exposing the system SQLite library under the required SONAME, the independent unmodified checkout completed with 168 passing, 3 failing, and 0 skipped tests. Failures were the host golden, the salted PIN sign-in test (30-second timeout), and the Partner host invitation test (120-second timeout). |

## Schema migrations

The source of truth is `lib/core/database/database.dart` and its `_upgradeDB` function.

| Version | Migration |
| --- | --- |
| 2 | Add category types and backfill existing starter categories. |
| 3 | Add partner snapshot key. |
| 4 | Seed the credit card payment category if missing. |
| 5 | Add savings goals, debts and filter presets. |
| 6 | Add transaction tags. |
| 7 | Add category hierarchy and limits, budget recurrence/groups, split parent IDs and account limits. Create templates, score history and sync queue. |
| 8 | Add transfer destination, backfill from notes and recalculate balances. |
| 9 | Add diagnostics. |
| 10 | Add transaction subcategory IDs. |
| 11 | Add intelligence report history. |
| 12 | Add weekly check-ins and planning metadata. |
| 13–14 | Add opening-balance and report audit support, integer minor-unit columns, backup metadata and balance audit log. |
| 15 | Add recurring transaction occurrence identifiers and index. |
| 16 | Add account display order. |
| 17 | Add credit card billing configuration. |
| 18 | Add account recurrence resume date. |
| 19 | Add transaction recurrence resume date and monthly-report catalog. |

## Gate 1 code paths

| ID | Sources and observations |
| --- | --- |
| BUG-001 | `lib/core/database/daos/category_dao.dart` selects the first remaining root by ID and writes it into `transaction_log`, `budget` and `transaction_template` in one transaction. `lib/pages/categories/categories_page.dart` and `category_form.dart` both call it through `categories_provider.dart`. The schema defines cascade for primary transaction and budget category references and SET NULL for subcategory references. Split entries are transaction rows identified by parent ID. |
| BUG-002 | `lib/pages/budgets/widgets/daily_spending_calendar.dart` calls Intl compact currency with `en_IN` and zero maximum fractional digits, after converting integer spend to a double. No other `NumberFormat.compact*` production call site was found. `lib/core/utils/currency_formatter.dart` and `money.dart` are the shared formatting layer. |
| MM-001 | `lib/core/analytics/daily_budget_calculator.dart` distributes residual paise to early days, adds same-month rollover, filters eligible expenses and resets rollover at month end. `monthly_budget_summary_provider.dart` combines the selected month's category budgets or plan with tracked transactions. `money_map_overview.dart` renders the current-day spendable balance. The similarly named `money_map_view_model.dart` estimates a different metric. |

## Ledger and release boundaries

- The database is opened as one local `money_manager.db`. Authentication supports profile selection, while the category, account, transaction, budget and template tables have no profile owner column. Some unrelated diagnostic and report tables already carry an owner. Adding an owner solely to category would leave existing shared ledger references ambiguous. End-to-end profile isolation requires an ownership migration spanning the ledger and a rule for assigning older data.
- Money Map reads transaction and budget rows without its own category-reference table. No persistent category rules or vector index are present. Partner Sharing generates separate encrypted snapshots using transaction and category presentation data. The partner snapshot ID space is independent of local category IDs.
- Category labels feed the ledger, budget and analytics views. Recurring occurrence tracking and split linkage live in the transaction layer. Category reassignment must preserve those linkage columns and all amount, account, date and note columns. SQLite export validates and repairs missing references on the staging copy. JSON export/import serializes category and ledger tables. Settings data clearing replaces or wipes the local ledger.
- Android uses API 34, NDK 27.0.12077973, Gradle 8.10.2 and Java 17 source compatibility. The workflow runs Flutter analysis and tests and Node snapshot tests. Debug uses debug signing. Protected signing requires separate authorization.

## Published Android package verification

The 96,541,907-byte Build 117 release APK matched the GitHub asset's SHA-256 digest `57d7edec93f8b8a27b487d10038357df39e7171d7f628f73d350fcd50d02cf9a`. Android build tools 34.0.0 `aapt dump badging` reported `com.example.money_manager`, versionCode 117, versionName 1.1.3, minimum SDK 26 and compile SDK 34. `apksigner verify --print-certs` verified the production signer SHA-256 fingerprint `be036266d1f5fec18450e0bf3d45ae31bdb87c9ef9581e4b742933718788feea`.
