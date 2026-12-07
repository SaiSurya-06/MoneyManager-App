# Gate 1 automated test report

## Runtime

- Flutter 3.27.4, Dart 3.6.2, Linux x64 and system SQLite exposed under `libsqlite3.so` for sqflite FFI.
- Baseline commit `be70fbfc45d7d13569a9aa27925b38397e986bed`.
- Baseline and candidate used `flutter test --no-pub --reporter json --concurrency 4`. Counts include visible tests and exclude setup, teardown and load events.

| Check | Baseline | Gate 1 |
| --- | --- | --- |
| `flutter pub get --enforce-lockfile` | PASS | Same lockfile |
| `flutter analyze --no-pub --fatal-infos` | PASS, 0 issues | PASS, 0 issues |
| Full Flutter suite | 168 passed, 3 failed, 0 skipped | 189 passed, 3 failed, 0 skipped |
| Category, account archive, backup, dialog targeted run | — | 28 passed |
| Final category and migration targeted run | — | 8 passed |
| Compact formatter and calendar targeted run | — | 5 passed before the ledger-scale review |
| Final ledger-scale and split-impact targeted run | — | 18 passed |
| Recovery, overview and help targeted run | — | 11 passed |
| `node --test sync-server/snapshot_v3.test.cjs` | — | 3 passed, 0 failed, 0 skipped |

Baseline failures were `PremiumErrorWidget Golden UI Test` (image mismatch), `existing salted PIN upgrades and remains usable for sign-in and confirmation` (30-second timeout) and `Partner host only issues an invite after uploading selected data` (120-second timeout). The repository's golden investigation documents prior host mismatch. Neither test code nor reference pixels were changed for these checks.

## Host measurements

A Dart 3.6.2 stopwatch probe performed 100,000 calls per sample on this Linux runner. The no-recovery fixture visits all 30 remaining days of a 31-day month. After the first warm-up sample, its three totals were 113,433, 162,673 and 118,965 microseconds. Compact INR formatting for amounts between 130,000 and 229,999 paise took 746,545, 602,788 and 762,649 microseconds per 100,000 calls. This measures host function time. Android startup, rendering and storage performance require device evidence.

The first candidate run reproduced the same three failures. The final rerun reproduced the same three baseline failures and passed all 21 additional Gate 1 tests. The JSON reporter elapsed times were 209,235 ms for the baseline and 174,051 ms for the final candidate. Run time varies with concurrent CPU work and these totals are test-run observations.

The salted PIN and Partner host invitation tests each passed when run individually. The PIN retry used a six-minute ceiling and completed in 17 seconds. The Partner retry used its existing timeout and completed in 43 seconds. The full-suite failures remain recorded above.
