# Independent profiles: internal financial integration report

Date: 9 December 2026. Branch: `feature/independent-financial-profiles`.
Production branch `main` is unchanged. `independentFinancialProfilesEnabled` stays
false, so the production router and database path are untouched.

## 1. Executive summary

The internal profile build now opens the real Money Manager financial interface
after a destination PIN unlock. Dashboard, Ledger, Accounts, Money Map, Categories,
Savings, Debts, analytics, monthly reports, account comparison and settings read and
write only the authorized profile's UUID SQLite file. A profile banner shows the
active profile and offers Switch and Lock.

Production-only surfaces stay off inside the internal build: backup and restore,
delete database, wipe data, Partner Sharing, the AI assistant, profile selection
from Settings and legacy widget shortcuts. They use the global database or live
credentials, so exposing them would break isolation.

Historical financial data is not read, copied, assigned or migrated.

## 2. Route activation matrix

All rows use `financialDatabaseSourceProvider`, which the profile scope replaces
with `ProfileBoundDatabaseSource` for the authorized UUID and session generation.
A fresh provider container per unlock removes stale provider state.

| Screen or service | Data access path | Required scoping change | Main risk | Existing tests | Missing tests | Readiness |
| --- | --- | --- | --- | --- | --- | --- |
| Dashboard | Scoped accounts, transactions, budgets, analytics, cards | None beyond scope override | Late refresh into a closed scope | Provider and foundation tests | Android UI (added) | Active |
| Ledger and transaction form | Scoped DAOs and direct scoped SQL | None | Stale list after switch | DAO and provider tests | Balance edit UI on device | Active |
| Accounts, transfers, archive | Scoped DAOs | None | Opening-balance edits | DAO, reconciliation tests | Device transfer flow | Active |
| Categories and archive | Scoped DAOs | None | Reassignment of ledger rows | Category tests | Device reassignment | Active |
| Credit cards and billing | Scoped account and transaction data | None | Statement transitions | Billing and reconciliation tests | Device statement toggle | Active |
| Money Map and budgets | Scoped budget DAO and planning provider | None | Month rollover | Budget tests | Device month change | Active |
| Reports and analytics | Scoped source passed to PDF service | Legacy health-score write is skipped | Report catalog keyed by synthetic profile id | Report and analytics tests | Device PDF share | Active |
| Settings (name, currency, theme, reminders) | Profile registry metadata and in-memory state | Removed legacy delete, wipe, backup, restore, switch user | Currency change must follow the active profile | Widget tests | Device theme check | Active, limited |
| Backup and restore | Legacy global service | Not exposed | Cross-profile restore | Encrypted backup service tests | Scoped UI | Hidden |
| Partner Sharing | Scoped local state, live rooms | Not exposed | Credential and snapshot exposure | Local and Node protocol tests | Two-room network | Hidden |
| AI assistant | Global and scoped SQL | Not exposed | Data disclosure | None | None | Hidden |
| Widgets and quick actions | Native channels | Shortcuts not registered in internal build | Locked-profile amount | Source review | Android widget test | Hidden |
| Notifications | Notification service | Daily reminder actions hidden with legacy settings tile behavior unchanged | Locked-profile content | Unit checks | Device check | Limited |

## 3. Feature completion matrix

| Area | Internal build status |
| --- | --- |
| Two or more independent UUID profiles | Complete |
| Destination PIN and lockout | Complete |
| Biometric same-profile re-unlock | Complete |
| Profile switch with revocation | Complete |
| Dashboard, ledger, accounts, categories | Active |
| Transfers and reconciliation | Active |
| Credit card limits, use and payments | Active |
| Money Map and monthly budgets | Active |
| Reports, analytics, monthly PDF | Active |
| Profile name, currency, theme | Active (registry metadata) |
| Backup, restore, CSV and SQLite export UI | Hidden (legacy global service) |
| Partner Sharing UI | Hidden |
| AI assistant | Hidden |
| Widgets and notifications for profiles | Disabled |
| Historical migration | Not started |

## 4. Security and isolation

- Every SQL operation acquires a lease from the authorized immutable context.
- A revoked or idle-expired session fails closed; the financial scope unmounts and
  the profile manager closes its connection.
- A fresh `ProviderScope` keyed by UUID and generation removes provider and cache
  state on every switch, and every financial notifier watches the authorized
  database source. When the shell locks or changes the profile, the source changes
  and the notifiers rebuild from their initial state, so the previous profile's
  accounts can never be rendered for the next one.
- The internal package keeps `com.example.money_manager.profile.authfix`.
- The analytics provider no longer writes health-score history to the legacy
  database inside a profile scope.
- Settings inside the internal build cannot close, delete or restore the global
  database, and cannot open Partner Sharing or the AI route.

## 5. Zero-paise reconciliation

Existing exact-paise tests continue to pass: transfers, credit-card purchase and
payment with overlapping account IDs, category spending, budget limits, backup and
restore totals, and the two-ledger isolation suite. Amounts remain integer paise in
the authoritative columns.

## 6. Automated test results

Local run of all tests on 9 December 2026 (Flutter 3.27.4):

| Check | Result |
| --- | --- |
| `flutter analyze` | 0 issues |
| `flutter test` | 227 passed, 1 failed, 0 skipped |
| GitHub Actions `Flutter CI/CD` on `2a50c3c` and `d1b368f` | passed |
| Profile foundation, internal auth and scenario subset | 35 passed |

The single failure is the known `PremiumErrorWidget` golden mismatch, 0.29% and
1497 pixels, on this Linux runner. It reproduces on the unchanged baseline and the
golden file was not modified.

New test: `test/unit/profile_financial_scenario_test.dart` creates two synthetic
profiles with different PINs, accounts, transactions, budgets and categories, then
loads the real providers for each profile. It checks exact minor-unit amounts,
independent budgets, wrong-PIN rejection and revoked-session rejection.

Android integration test
`integration_test/profile_auth_android_test.dart` now also creates two synthetic
profiles in a dedicated root, seeds distinct accounts, unlocks each profile,
navigates to Accounts, confirms only the authorized account is visible, rejects the
wrong destination PIN, switches profile, and confirms the destination profile shows
none of the source profile's accounts, then confirms data after restart. All three
tests pass in the `profile-auth` job of run `48332906036`.

## 7. Android integration evidence

Final candidate commit `d1b368f8427b401a3bee50de727c681ce73aada0` on
`feature/independent-financial-profiles`. GitHub Actions run
`48332906036` (`Android profile integration`):

| Job | Result |
| --- | --- |
| `profile-auth` (authentication, isolation, restart) | passed |
| `profile-launch` (cold, warm, force-stop restart) | passed |
| `profile-apk evidence` | passed |

| APK field | Value |
| --- | --- |
| Package | `com.example.money_manager.profile.authfix` |
| Version code | `200027` |
| Version name | `1.1.3` |
| Bytes | `140794199` |
| SHA-256 | `dfc638d836f9128426473f0cb4dde561cb904a2456981a520c83c5eb0967a7fd` |
| Signature | APK Signature Scheme v2, one signer |
| Signer certificate DN | `C=US, O=Android, CN=Android Debug` |
| Signer certificate SHA-256 | `b3cbaea6cbfb5c37b04faeca0cf8f3f1e1666aaf9687ed5aebe1778ad4c5fd58` |

The APK is signed with the runner debug key because no owner internal keystore is
configured. The certificate therefore changes on every run and this build cannot
update an earlier internal build in place; see FIN-4.

The workflow publishes these values as a check annotation and in the run step
summary, so repository admin rights are not needed. The failure-only annotation
leaves the same channel able to reproduce a failure excerpt when a run is red.

## 8. Performance and stability

Cold launch, warm launch and restart after force-stop pass on the API 34 x86_64
emulator in the `profile-launch` job. No application crash or ANR was classified.
Quantitative frame timing is not measured on a physical device.

## 9. Defect register

| ID | Description | Status |
| --- | --- | --- |
| FIN-1 | A late analytics refresh published into a disposed provider after a profile switch. | Fixed; mounted guards added. |
| FIN-7 | The internal app's financial providers resolved the legacy ledger, and after a switch a provider could keep the previous profile's accounts. | Fixed; the shell publishes the authorized bound source and providers rebuild when it changes. |
| FIN-2 | Internal settings exposed legacy delete, wipe, backup and restore. | Fixed; hidden in internal mode. |
| FIN-3 | The internal build started Partner Sharing and product quick actions. | Fixed; not started in internal mode. |
| FIN-4 | Stable internal signing needs an owner keystore; the runner debug signer changes between runs. | Open; configuration dependency. |
| FIN-5 | Golden image mismatch 0.29%. | Baseline environment issue; golden unchanged. |
| FIN-6 | Partner Sharing two-room network test needs an Apps Script deployment. | Open; outside this scope. |

## 10. Changed-file inventory

- `lib/core/profiles/internal_profile_financial_app.dart` (new): scoped router,
  profile auth adapter, banner.
- `lib/core/profiles/profile_internal_test_shell.dart`: mounts the financial app and
  records activity.
- `lib/core/profiles/profile_scope.dart`: internal mode flag and extra overrides.
- `lib/core/profiles/profile_foundation.dart`: registry metadata update.
- `lib/core/profiles/internal_profile_app.dart`: optional test root and log line.
- `lib/providers/auth_provider.dart`: optional profile load for the internal adapter.
- `lib/providers/analytics_provider.dart`: disposal guards and legacy score skip.
- `lib/pages/settings/settings_page.dart`: hidden legacy actions in internal mode.
- `lib/pages/more/more_page.dart`: hidden partner and AI entries in internal mode.
- `lib/widgets/navigation/scaffold_with_bottom_nav_bar.dart`: no partner service or
  quick actions in internal mode.
- `android/app/build.gradle`: optional stable internal signer.
- `integration_test/profile_auth_android_test.dart`: two-profile financial UI test.
- `test/unit/profile_financial_scenario_test.dart` (new).
- `.github/workflows/android_profile_integration.yml`: UI path triggers, failure
  annotation, APK evidence annotation.
- `docs/PROFILE_ANDROID_UAT_CHECKLIST.md`: device checklist.

## 11. Known limitations

- Backup, restore, export and Partner Sharing have no scoped internal UI yet.
- Widgets and notifications do not show profile data; they stay disabled.
- Theme, currency and reminders are held in memory and in registry metadata; they
  reset to defaults when the app restarts.
- The synthetic profile id used for report catalog keys is derived from the UUID.
- The internal APK uses the runner debug signer unless an internal keystore is set.

## 12. Remaining approvals

- Physical-device acceptance of the consolidated candidate.
- Reviewed scoped backup and restore UI with destination reauthentication.
- Two-room Partner Sharing deployment.
- Explicit approval for historical migration and for production activation.

## 13. Recommendation

The internal candidate is **GO for one consolidated physical-device UAT** and
**NO-GO for production**. No historical data is migrated, production stays on the
legacy path, and no production release is published.
