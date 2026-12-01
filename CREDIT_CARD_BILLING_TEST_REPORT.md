# Credit card billing test report

The accepted Build 88 baseline at `5b70bddbfd151b3fc35567ea59d385c48fbf7edc` passed locked dependency validation, fatal-info analysis and all 127 Flutter tests.

| Evidence | Result |
| --- | --- |
| CC-001–025 | Host engine, SQLite and widget fixtures cover optional configuration, independent schedules, cutoff inclusivity, month and year boundaries, unpaid carry-forward, credit and payments, posted refunds, historic changes and archive preservation. |
| RG-001–009, RG-012, RG-016 | Host coverage includes migration, unchanged ledger and account openings, net worth and available credit, purchase and settlement classification, backup round trips, and the existing Money Map tests. |
| RG-010–011 | The existing Apps Script and Flutter partner tests run on the feature. The card's private billing metadata is absent from the share map. Repeat two-device Android UAT is pending. |
| RG-013 | Host widgets checked dark mode at 390 logical pixels and light mode at 320 logical pixels and 2× text scale. |
| RG-014 | Four cards over 10,000 entries reconciled in 79,181 µs total in one local host test run. Billing is off the UI isolate. Device frame time and startup performance remain unmeasured. |
| RG-015 | Existing authentication automated tests run on the feature. Device authentication and TalkBack are pending. |

## Reconciliation through the existing DAO

Amounts are in INR. Recorded purchases and transfers use the existing transaction DAO. The statement-close scenario is independent of the payment sequence.

| Scenario | Billed | Unbilled | Outstanding | Available credit | Bank balance | Combined net worth |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Initial | 10,000 | 10,000 | 20,000 | 80,000 | 50,000 | 30,000 |
| A · Statement close | 20,000 | 0 | 20,000 | 80,000 | 50,000 | 30,000 |
| B · Partial payment | 6,000 | 10,000 | 16,000 | 84,000 | 46,000 | 30,000 |
| C · New purchase | 6,000 | 13,000 | 19,000 | 81,000 | 46,000 | 27,000 |
| D · Advance payment | 0 | 9,000 | 9,000 | 91,000 | 36,000 | 27,000 |

All assertions use exact minor units. At close, the fixture compares all original ledger account columns and confirms no transaction was added.

[Dark host screenshot](docs/credit-card/detail-dark.png) · [Light host screenshot at 2× text](docs/credit-card/detail-light-large-text.png)

Production publication, device billing UAT, TalkBack, launch and frame profiling, live Google Drive, live two-device partner regression and native upgrade acceptance remain pending.
