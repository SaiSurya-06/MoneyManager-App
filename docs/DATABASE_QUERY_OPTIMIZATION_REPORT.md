# Database query optimization

Schema 21 adds `CREATE INDEX IF NOT EXISTS transaction_log_date ON transaction_log(date)` in both fresh creation and additive upgrade. Ledger rows, amounts, categories, and account balances are untouched. The affected budget month reads use `date >= YYYY-MM-01 AND date < next-month-01`, which includes date-only and ISO timestamp values. `getAutoSuggestedLimits` uses a direct prior-month upper bound. Weekly/biweekly arithmetic and rollover logic are unchanged.

`EXPLAIN QUERY PLAN` on the 100,000-row synthetic fixture changed from `SCAN transaction_log` to `SEARCH transaction_log USING INDEX transaction_log_date (date>? AND date<?)`. Median of five runs: 22.489 ms old versus 0.489 ms new; grouped minor-unit totals matched. Index storage and write cost were not measured on device. The migration test verifies row preservation, idempotence, plan selection, and December minor-unit sum.

Other potential costs remain: full history loading, recurrence template lookups, and report aggregations. They require representative device traces before structural changes.
