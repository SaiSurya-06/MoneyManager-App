# Performance benchmark report

Only a **host SQLite query microbenchmark** has run. It uses deterministic, synthetic account/category/type/date/minor-unit rows and median of five queries per size. It does not benchmark rendering, scrolling, device storage, or APK startup.

| Rows | Old `strftime` ms | Indexed range ms | Totals equal |
| ---: | ---: | ---: | :---: |
| 100 | 0.021 | 0.002 | Yes |
| 1,000 | 0.204 | 0.002 | Yes |
| 5,000 | 1.173 | 0.021 | Yes |
| 10,000 | 2.439 | 0.034 | Yes |
| 50,000 | 11.573 | 0.205 | Yes |
| 100,000 | 22.489 | 0.489 | Yes |

Command: `python3 scripts/benchmark_sqlite_date_query.py`. Host timings vary by machine and cache. The full requested dashboard, ledger search/scroll, transaction mutation, account/card navigation, Money Map, report, memory and repeated-navigation matrix is **BLOCKED** pending a physical Android device and a privacy-safe imported dataset. See `ANDROID_MANUAL_UAT_CHECKLIST.md`.
