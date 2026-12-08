# Independent profile test strategy

Gate 1C-A adds **design only**. No isolation test can truthfully pass until infrastructure and modules are implemented. Preserve existing 193 Flutter tests, three Node snapshot tests, 31 Gate 1 functional scenarios and Build 119 performance behavior; do not skip tests or loosen assertions.

## Synthetic fixtures

Create profile A UUID and profile B UUID with separate finance files. Give both account ID `1`, transaction ID `1`, category ID `1`, budget ID `1`, the same month and the same report name, but different balances, currencies, categories, card liabilities, PINs, room credentials and budget plans. Include transfers, split parent/children, recurring template/posted occurrence, archived category/Uncategorized, credit card payment, savings, debt, weekly check-in, report and Money Map deficit/recovery. A third legacy shared DB contains mixed and whole-owner variants. Use synthetic data only.

## Gate-by-gate test matrix

| Gate | Automated acceptance |
| --- | --- |
| B: infrastructure | No unauthenticated file open/query; A PIN cannot open B; B file not prefetched; UUID immutable on rename; overlapping IDs isolated; stale async read discarded after switch; old write commits/rolls back in A only; failed open/secure-store write leaves lock screen; new profile receives independent defaults |
| C: modules | A cannot query B transaction, mutate B account/category, view B report, affect B budget/Money Map/card/debt/goal/intelligence; transaction save and transfers remain atomic; no stale provider/cached/Android-widget values after switch; background recurrence/report/notification bound to source context |
| D: migration | Single-profile explicit consent; multiple-profile one-owner selection; mixed graph conflict blocks; cancellation preserves original; restart after each journal state; low storage/corrupt input/rename failure; repeated attempts do not duplicate; source IDs and all linked rows preserved; zero-paise reconciliation; original retained |
| E: sharing/backup/privacy | Two rooms and overlapping IDs; private/unshared exclusions; A room never shown in B; revocation/stale network result; partner snapshot never becomes owned row; profile-only SQLite/JSON/CSV/Drive export; no PIN verifier; wrong destination/foreign profile restore blocked; interrupted restore and per-profile deletion cannot touch another UUID |
| F: acceptance | Full Flutter/Node/static analysis, Android profile and signed-upgrade validation, physical-device A/B UAT, large text, light/dark themes, restart, 30-minute navigation/memory and same-device performance comparison |

Run `flutter analyze --no-pub --fatal-infos`, full `flutter test --no-pub`, `node --test sync-server/snapshot_v3.test.cjs`, SQLite FFI migration/fault tests and targeted profile isolation suites at each applicable gate. Assert `PRAGMA quick_check`, `foreign_key_check`, exact source/destination ID sets and zero-paise balances/liabilities/net worth. In widget/integration tests, pause an A request, switch to B, complete A, and verify no A values are rendered. Test the reverse direction too.

Performance regression: compare Build 119 profile baseline and each candidate on the same Android device/dataset for cold/warm auth, switch latency, scrolling frame timings, DB open count, heap and CPU. Device results remain **BLOCKED** until measured; emulator success cannot stand in for them.
