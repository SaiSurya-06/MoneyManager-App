# Controlled independent-profile internal candidate

Branch: `feature/independent-financial-profiles`. Baseline: `b1165ad`. Production flag `independentFinancialProfilesEnabled` remains false.

The ARM64 Profile build sets `INTERNAL_INDEPENDENT_PROFILES=true` at compile time. `main.dart` selects the restricted shell only when that flag and Flutter profile mode are both true. The Android package is `com.example.money_manager.profile`, separate from production `com.example.money_manager`; its launcher label says “Money Manager Profiles (Internal)”. Its Android backup configuration excludes the profile sandbox from automatic cloud/device backup. The registry, credential keys and finance SQLite files belong to the test package. No legacy ledger is opened, assigned or copied by this shell.

Reachable: create an empty UUID profile in INR, enroll a PIN, select a destination, authenticate with its PIN, same-profile biometric re-unlock within the session window, lock, and view scoped counts for accounts, transactions, categories and budgets. The shell has no full dashboard or financial CRUD route. Every other financial screen, legacy backup, Partner Sharing, report, export and settings route is blocked. This is an intentionally narrow activation test, not full independent-profile UAT.

The source tests cover UUID separation, wrong PIN/lockout, credential change, session revocation, scoped DAOs, backup cryptography and recovery, category/recurrence and credit-card isolation, and shell idle hiding. They do not establish physical biometric success, full navigation, two-room sharing, end-to-end backup UI or performance. The initial profile-mode Android launch needs fresh product-owner testing.

The candidate uses the workflow's debug signing configuration. A new GitHub runner may generate a different debug certificate from the earlier `.profile` APK; compare fingerprints before installation. If Android reports a signature conflict, uninstall only `com.example.money_manager.profile` and install the new test APK. Never remove `com.example.money_manager`.

Decision: **GO for restricted authentication and empty-ledger isolation UAT after artifact verification; NO-GO for full independent financial-profile UAT, production activation or historical migration.**
