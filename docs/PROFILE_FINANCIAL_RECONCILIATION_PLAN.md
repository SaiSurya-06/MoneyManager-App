# Profile migration financial reconciliation

Reconcile source *snapshot* to each approved destination and, for a separately approved mixed mapping, to the union of destinations. Use integer minor units for every monetary comparison. `REAL` compatibility columns may remain for old readers but cannot decide equality. The migration must not call ordinary account-adjustment insertion methods while copying already-posted transactions; copy persisted rows in dependency order and validate balances afterward.

## Baseline manifest

- Schema version, table names/counts, sorted primary-key digests and `quick_check`/`foreign_key_check` status.
- Account IDs, `initial_balance_minor`, `balance_minor`, archive state and card limit/minimum values; card billed/unbilled/outstanding liability by existing billing engine and statement dates.
- Transaction IDs, `amount_minor`, account/category/subcategory IDs, transfer destination, `parent_id`, recurrence template/occurrence IDs, dates and type. Count source roots and splits separately; never double-count a parent and its split child in summaries.
- Category IDs/parent hierarchy/archive/Uncategorized flags, budget limits by month/category, `planning_meta`, rollover/recovery inputs, templates, goals, debt balances/payments, check-ins, intelligence histories, audit rows and report catalog/history.
- Report-file relative paths, sizes and SHA-256 values, plus SQLite/JSON backup manifest IDs. Sensitive names and notes stay in private manifest storage.

## Validation algorithm

1. Require source and destination `quick_check=ok` and zero `foreign_key_check` rows. Verify every referenced account/category/template/parent exists in the same destination, including legacy note-encoded transfer targets.
2. Require identical approved transaction ID sets and per-type minor-unit sums, no duplicates, and no extra transaction. Preserve recurrence scheduled-date uniqueness and historical classifications.
3. Recompute account balances with the existing finance engine, then compare each stored balance and total net worth in paise. Recompute card liabilities, billed/unbilled and due dates. Require **zero paise** difference for every metric.
4. Compare budgets, Money Map daily allocations/rollover/recovery, goals/debts and report source totals for representative historical and current months. Compare report file checksums or retain source pending regeneration with an explicit outcome; do not silently mark a missing report valid.
5. For a mixed-owner plan, require every source financial row to map to one destination exactly once. Use an explicit source-ID → `(UUID, local ID)` manifest, preserve source IDs when possible, and compare the combined approved ledgers to source totals without double counting a copied category definition or a transfer. A cross-owner transfer or ambiguous shared account blocks the plan.

Any failed count, ID, reference, checksum or paise assertion leaves registry activation blocked. Tests must cover zero, 1, 100, 10,000 and large synthetic rows; split/transfer/card/recurrence fixtures and repeated migrations. Existing Gate 1 BUG-001/BUG-002/MM-001 and Build 119 tests remain mandatory.
