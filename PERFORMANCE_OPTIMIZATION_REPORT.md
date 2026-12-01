# Performance optimization

No representative Android device was attached. Cold launch, warm launch, PIN-to-dashboard median and P95, first-time migration, biometric interaction, frame times, memory growth, database latency and network throughput remain unmeasured. The production login report of 15–20 seconds is user-reported.

| Check | Baseline | Candidate | Scope |
| --- | --- | --- | --- |
| Track rendering at 390 logical pixels | 8.4-pixel horizontal RenderFlex overflow | No exception in the seeded capture | Host Flutter renderer |
| Track rendering at 320 logical pixels with 2× text | Four category-card overflows before the final wrap change | No exception after wrapping the category labels and totals | Host Flutter renderer, light theme |
| Analytics orchestration events for the Track capture | 3 calls, with one calculation and two cache hits | 1 calculation | Single seeded capture on each revision. Counts describe that run only. |
| Rollover queries for N budget categories | Up to 2N reads for rollover data | 1 read when any budgets exist | Source comparison. Spending analytics and other queries are outside this count. |
| Host initial guest detection | Existence check followed by full host upload and a second download | Apply the guest response already received by the poll | Source comparison. Regular manual sync still uploads and downloads. |
| SQLite backup and restore | No comparable stopwatch run | 10,000-transaction WAL fixture passed | Host SQLite through sqflite FFI |

Use the same device, datasets, signed/profile builds and connection for both revisions. Record cold and warm launch separately, capture frame and isolate traces at 0, 100, 1,000, 5,000 and 10,000 transactions, and collect repeated measurements for median and P95. Migration and biometric prompt interaction need their own distributions.
