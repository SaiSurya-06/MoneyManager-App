# Gate 1C-C DAO isolation

The account, transaction, category, budget, savings, debt, weekly check-in and diagnostic DAOs accept `FinancialDatabaseSource`. The scope supplies a `ProfileBoundDatabaseSource` captured at authentication. Its database adapter reacquires a manager read or write lease for every operation. The source throws when the session generation is revoked. Transaction callbacks run inside the manager's existing write transaction; the adapter does not nest another SQLite transaction.

Synthetic tests create separate files with overlapping account IDs and verify account, transaction and budget separation. A transfer test checks exact minor-unit balance reconciliation. Legacy constructors retain their original default for the production route. Direct use of those defaults inside a future independent route remains prohibited.
