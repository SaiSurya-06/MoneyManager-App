# Category deletion fix report

The shared confirmation dialog covers the swipe and edit-form entry points. It shows current linked transaction counts and their total in minor units, plus budgets used by Money Map, templates, split items and subcategories. Archive is the initial selection when dependencies exist. A destination starts blank and the user must choose one before confirming an explicit move. The total counts a matching parent transaction once when its split items also match. The DAO reloads impact in the write transaction and rejects stale confirmation, incompatible destinations and overlapping monthly budgets.

Schema 20 adds the archive and system Uncategorized flags with safe defaults and a partial unique index on Uncategorized type. Archiving retains existing ledger and budget references and hides the category and its descendants from new transaction selection. Archived category rows can be restored from Manage Categories. Explicit moves retain financial fields and invalidate affected saved monthly reports. The app retains the existing shared ledger scope. Category rules and a separate Money Map entry table are absent from the audited schema.

| Criterion | Automated evidence | Result |
| --- | --- | --- |
| No implicit move, including the exact Shopping/Food case | Deleting Shopping without a decision preserves all 25 transactions and Food | PASS |
| Empty removal | empty category can be deleted after impact review | PASS |
| Keep transaction count, account balances, net worth and card liabilities | explicit move preserves split linkage, counts, balances, net worth and card liabilities | PASS |
| Archived classifications and historical labels | archive and restore preserve category labels and transaction references | PASS |
| Reconciliation through budgets, templates and child categories | explicit category reassignment preserves ledger rows and rolls back on deletion failure | PASS |
| Uncategorized type, uniqueness, protection and later manual categorization | Uncategorized is type-specific, reusable, protected, and editable on the transaction | PASS |
| Cancel and explicit destination | category removal defaults to archive, requires a destination and cancels without writes | PASS |
| Failure or incompatible records leave state intact | incompatible or stale choices and overlapping budgets leave records unchanged and simulated delete trigger rollback | PASS |
| Legacy migration and backup | v17 upgrade keeps the real ledger and retries after rollback, JSON round trip and v19 upgrade preserve category data, F08 backup suite | PASS |
| Full rendered category-report parity after a move | Classification rows and retained labels were verified in SQLite. Report UI parity across each view was not exercised. | NOT TESTED |
| Per-profile isolation | Existing credential profiles share the account, category, transaction, budget and template tables. No owner can reliably be inferred for old financial rows. | BLOCKED |

For an explicitly deleted parent, a compatible replacement can retain its existing children. An Uncategorized move is unavailable while subcategories exist, since an income/expense split fallback does not provide a single compatible new parent. Archive keeps the hierarchy in place. Historical misclassifications require backup evidence for a separate repair. See the category deletion root-cause report.

The prior account-archiving regression expected implicit category reassignment and child detachment. It now confirms an explicit target and child reparenting, with the ledger, budget, template, balance and rollback assertions retained.
