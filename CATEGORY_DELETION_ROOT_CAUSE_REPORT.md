# Category deletion root cause

On `be70fbf`, the regression “Deleting Shopping without a decision preserves all 25 transactions and Food” failed with 25 returned rows for Food, where the expected count was zero. The seed used Food ID 1, Shopping ID 2 and 25 expense rows at 73,800 paise each, for a total of 1,845,000 paise.

The category list swipe action and the edit form called the same provider and DAO. The original DAO selected the lowest remaining root ID and explicitly ran an UPDATE with that ID on transactions, budgets and templates. SQLite stored the new Food IDs. The calendar, transaction list, analytics, and Partner Sharing read that stored category. This was a ledger classification change.

The corrected flow reads impact and requests an explicit action. Empty deletion checks dependencies within the write transaction. Archiving keeps the row and all references. Reassignment uses the chosen compatible destination or protected Uncategorized IDs and validates dependencies again before committing. Existing records with prior wrong assignments require independently verified backup evidence, ideally comparing stable transaction IDs and record metadata. No historical categories are inferred or repaired automatically.
