# Performance change financial integrity

This branch does not change paise arithmetic, account adjustment rules, transaction atomicity, split handling, card billing, or Money Map recovery formulas. The v21 schema change adds only a date index. Month queries retain the same half-open ISO calendar window and SQL filters. The migration test checks unchanged ledger rows and a zero-difference December sum; the synthetic benchmark also compares old/new grouped minor-unit totals at six sizes.

Three complete GitHub Flutter suites passed 193/193 tests on the stabilized application code; all three Node snapshot suites passed 3/3. The v21 index migration test passed. Full physical-device reconciliation, Partner Sharing both directions, restore/export, and in-place production upgrade are **NOT YET VERIFIED** for Build 119. Gate 1's earlier seeded financial checks and 31 accepted functional scenarios remain the known baseline. Do not treat SQL equivalence alone as complete financial UAT.
