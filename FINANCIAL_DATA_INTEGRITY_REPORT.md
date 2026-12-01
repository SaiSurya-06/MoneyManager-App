# Financial data integrity

| Fixture | Operation | Observed result |
| --- | --- | --- |
| Savings account with opening balance 5,001 minor units and 10,000 credits of 1 each | Export an active WAL database and restore | One account and all 10,000 rows restored. Sum 10,000, opening balance 5,001 and current balance 15,001. |
| Device-local user with PIN verifier and a second device backup containing an account | Restore | Destination profile and verifier retained. Imported account expected balance 5,000 minor units. |
| Bank, cash and legacy credit accounts with transactions and opening balances | Run the existing v12 through v14 migration fixture and reconcile | Targeted migration fixture passed with opening balances and historical ledger retained. |
| Bank account and credit card with purchases and bill settlements | Reconcile against fixture | Bank balance 4,000,000 minor units. Credit liability −500,000 minor units. |
| Eligible and excluded expenses and deterministic daily allocations | Run calculator and budget-inclusion tests | See host-suite results in the regression report. |

The SQLite tests use the established integer minor-unit reconciliation. Signed-APK installation, restart on Android, complete product workflows and two-device transfer still need independent verification. The checks exercised synthetic data only.

## UAT regression fixtures

November spending of ₹8,000, ₹13,000 and ₹11,000 yields ₹3,000 unused, ₹2,000 overspent, and zero variance respectively. Each December fixture opens at ₹11,000 with zero carry. The 28-, 29-, 30- and 31-day calculations and year transition sum to exactly 1,100,000 paise. An edited transaction marks both affected report months outdated. A subsequent delete marks only its saved month and reconciles the account balance back to zero in the fixture. The WAL fixture still preserves 10,000 transactions and all integer balances.
