# PERF-002 root cause analysis

Status: **partially confirmed; physical-device diagnosis blocked**. Build 118 UAT reported 45/46 scenarios passing, with scrolling/navigation the only failed regression. The tested APK was Flutter debug mode. No device model, Android version, logcat, frame trace, or representative dataset was supplied, so the contribution of device hardware, debug overhead, and any Gate 1 regression cannot be quantified.

Confirmed from source:

1. `TransactionsPage.build` calls `getFilteredTransactions` on every rebuild. The method filtered and sorted the entire saved/projected history every time, even when transaction and filter state were unchanged. The new two-variant cache returns the same list for the same immutable state and invalidates on every state replacement. Account-filter membership and search normalization are prepared once per call.
2. `AuthNotifier._loadProfiles` waited for a platform biometric capability request before publishing the PIN/setup state. That request is not required to gate private data. The PIN screen now appears after the profile database result; biometric availability updates afterward.
3. Monthly budget SQL used `strftime('%Y-%m', date)` on ledger rows. SQLite could not use a normal date index for that predicate. A synthetic host probe showed a scan; the half-open ISO date range uses the new `transaction_log_date` index.
4. Startup/background paths include recurrence posting, notification scheduling, and monthly report catch-up. They are candidates for device tracing, but no causal performance claim is made yet.

The prior GitHub emulator launch job reported success while Android displayed a **Process system isn't responding** dialog. Its pixel heuristic counted the system dialog. The smoke test now rejects incomplete `am start` and system ANR dialogs. An accelerated macOS runner did not complete emulator startup before its job was cancelled (Actions run `47827264295`); it produced no app startup screenshot. Emulator launch remains **BLOCKED by CI runner**, and neither run is physical-device UAT.

Build 117 versus 118 profile-mode device comparison remains **BLOCKED**. See `PERFORMANCE_BASELINE_REPORT.md` and `ANDROID_MANUAL_UAT_CHECKLIST.md`.
