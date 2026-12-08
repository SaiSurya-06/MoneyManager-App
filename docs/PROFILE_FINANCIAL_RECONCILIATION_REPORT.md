# Gate 1C-C financial reconciliation

Synthetic profiles use distinct SQLite files with overlapping local IDs. Tests verify scoped account, transaction and budget reads; snapshots; transfer debit/credit; and exact integer-paise balances. The transfer reconciliation test expects a zero-paise difference. Existing application tests continue to cover ledger arithmetic and financial business rules.

Gate 1C-E adds an encrypted same-UUID backup/restore test. It verifies a 1,234-paise transaction and matching negative account balance after restore and confirms the second profile remains empty. It rejects a different destination UUID before replacement.

A second synthetic DAO test posts recurring transactions once, archives their category without reassignment, and verifies that a different profile with the same local category ID has no transactions and an unarchived category.

A scoped credit-card test records a 2,001-paise purchase and 1,000-paise payment, leaving a 1,001-paise liability. Another profile reuses the same account IDs but has no liability or transactions.

Historical ledgers were not migrated or copied. Physical-device account totals, credit-card liabilities, split transactions, recurring jobs, and net worth have not been reconciled across a complete activated profile experience. Those remain validation requirements.

The automated scoped DAO fixture now verifies A: opening 5,000,000 + income 1,000,000 - expense 250,000 = **5,750,000 paise** (₹57,500); B: opening 10,000,000 + income 2,500,000 - expense 800,000 = **11,700,000 paise** (₹1,17,000). Each actual account balance differs from its target by zero paise. Both profiles reuse local account and transaction IDs, and switching back to A recovers only A's records. This is an automated DAO test, not a complete restricted-UI UAT pass.
