# Independent profiles: consolidated gap audit

Branch baseline: `a843671` (IP-AUTH-001 source `11cd01d`). This audit distinguishes source implementation and automated evidence from physical acceptance. No historical financial records are migrated or assigned.

| Area | Source state | Automated evidence | Remaining gate |
| --- | --- | --- | --- |
| Gate 1C-A architecture | Separate UUID ledger ADR, ownership and migration plans | Source review | Design accepted; migration execution still separately gated |
| Gate 1C-B foundation | Registry, UUID credential, session, per-profile SQLite manager, lease/revocation | Profile foundation tests | Physical secure-storage, biometric and lifecycle UAT |
| Gate 1C-C financial core | Scoped DAOs/providers for accounts, transactions, transfers, categories, budgets, Money Map, cards, savings, debts, recurrence, analytics and intelligence | Unit/DAO/provider and exact-paise synthetic tests | Full screen navigation remains blocked by restricted shell |
| Gate 1C-D migration | Readiness and risk documents only | No historical migration test on real data | Explicit ownership and migration approval, then device UAT |
| Gate 1C-E services | Scoped encrypted backup/restore, Partner Sharing local state, PDF catalog, CSV/JSON exports, widget mask and notification suppression | Backup/recovery, scoped DAO and Node snapshot tests | No internal backup, sharing, report or export route; two-room and file lifecycle UAT unavailable |
| IP-AUTH-001 | PIN enrollment race and ambiguous UI error corrected | Widget, PIN/restart, session, lockout tests; CI passed | New APK physical acceptance pending |
| Gate 1C-F | Full regression and candidate preparation partly automated | CI Flutter/Node/build checks | Same-device performance, full-route financial UAT, production-signed upgrade proof and owner acceptance pending |

## Reachable-route inventory

The internal shell exposes profile creation, PIN unlock, same-profile biometric re-unlock, locking and read-only scoped counts for accounts, transactions, categories and budgets. It does not route to the legacy `MoneyManagerApp`. The ordinary production router remains legacy-only; `independentFinancialProfilesEnabled` is false. All full financial screens and service actions are blocked from the shell. This protects profile isolation but prevents claiming full financial UI completion.

Source inspection finds financial providers using `financialDatabaseSourceProvider`; legacy constructor defaults remain in DAOs. `settings_page.dart` still closes `AppDatabase.instance`, and legacy backup and global routing remain unscoped. Directly exposing those routes would be unsafe. Backup/restore requires its own reviewed UI with destination PIN reauthentication. Partner Sharing still requires two-room network tests; no Apps Script deployment is changed. Scoped Excel export remains disabled. Widget amounts are masked for a locked profile; no physical widget test has passed.

## Feature-by-feature isolation disposition

"Scoped core" below means the UUID-bound DAO/service is implemented and has synthetic automated coverage. It does **not** mean the corresponding screen is usable in the internal APK. All rows retain the production legacy path. Revoked `ProfileBoundDatabaseSource` leases reject further reads/writes; the internal shell removes its scoped provider subtree on lock or switch.

| Feature | UUID data path and switch protection | Automated coverage | Internal APK limitation |
| --- | --- | --- | --- |
| Accounts and transactions | Scoped DAOs/providers; overlapping local IDs remain in separate UUID SQLite files | Two-ledger isolation, provider stale-load, exact-paise transfer tests | Counts only; edit, transfer and ledger screens blocked |
| Credit cards | Card-related transaction/account queries flow through scoped providers | Scoped financial source and reconciliation tests | Card screen, bill/payment journey and liabilities not end-to-end tested |
| Budgets and Money Map | Scoped budget DAO/provider, analytics and Money Map source | Scoped DAO/provider tests | Counts only for budgets; Money Map screen blocked |
| Reports and exports | Scoped report history/catalog and CSV/JSON source; revoked context rejected | Scoped report and export unit tests | Report/file UI blocked; scoped Excel export disabled |
| Backup and restore | Same-UUID encrypted service with staged integrity check and session revocation | Two-profile wrong-destination, tamper and rollback tests | No approved destination confirmation, reauthentication or file-picker UI |
| Partner Sharing | UUID local state and room credential keys; scoped outbound snapshot | Local scoped tests and three Node protocol tests | Sharing UI and real two-room network test blocked |
| Widgets and notifications | Locked widget mask and scoped financial-notification suppression | Source/unit checks | Native widget/notification lifecycle on Android unverified |

No cross-profile financial screen claim can be made while the full routes are blocked. Existing unit tests prove specific services and DAOs, while Android integration currently targets the real PIN/secure-storage/session path. Feature-specific screen navigation and external-service behavior require separate reviewed wiring before full Gate 1C-F acceptance.

## Android automation and infrastructure

The former smoke workflow uses macOS Intel API 34 emulation. Earlier evidence showed System UI and `com.android.phone` ANRs, null UI hierarchy, activity-start timeouts and gray/dialog screenshots. These are inconclusive infrastructure observations, not proof of a Flutter crash. A new Linux KVM workflow runs a synthetic profile-authentication integration test with the real Android secure-storage and SQLite plugins. It records test output, logcat, screenshot and app-versus-system ANR classification. Session expiry, financial DAO isolation, encrypted backup/recovery, and zero-paise arithmetic remain deterministic unit tests; Android UI automation does not replace physical-device acceptance.

## Gate decision

Continue automated QA and scoped source fixes. Do not expose legacy-backed financial routes, migrate historical data, or activate normal production profiles. Full independent-profile UAT and Gate 1C-F acceptance remain **NO-GO** until the blocked routes have reviewed scoped UI paths and the owner accepts one consolidated device session. Quantitative performance and production upgrade signing remain unmeasured.
