# Gate 1C-C financial reconciliation

Synthetic profiles use distinct SQLite files with overlapping local IDs. Tests verify scoped account, transaction and budget reads; snapshots; transfer debit/credit; and exact integer-paise balances. The transfer reconciliation test expects a zero-paise difference. Existing application tests continue to cover ledger arithmetic and financial business rules.

Gate 1C-E adds an encrypted same-UUID backup/restore test. It verifies a 1,234-paise transaction and matching negative account balance after restore and confirms the second profile remains empty. It rejects a different destination UUID before replacement.

Historical ledgers were not migrated or copied. Physical-device account totals, credit-card liabilities, split transactions, recurring jobs, and net worth have not been reconciled across a complete activated profile experience. Those remain validation requirements.
