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

## Build 80 export integrity follow-up

Deterministic host SQLite WAL fixture. The transfer and card settlement use a separate archived clearing account with ₹3,000 opening funds. The card has a signed ledger balance of −₹2,000 and a displayed liability of ₹2,000.

| Account (minor units) | Opening | Before | After SQLite | After JSON | After CSV |
| --- | ---: | ---: | ---: | ---: | ---: |
| Bank | 2,000,000 | 2,200,000 | 2,200,000 | 2,200,000 | 2,200,000 |
| Cash | 500,000 | 400,000 | 400,000 | 400,000 | 400,000 |
| Savings | 1,000,000 | 1,200,000 | 1,200,000 | 1,200,000 | 1,200,000 |
| Credit card | 0 | −200,000 | −200,000 | −200,000 | −200,000 |
| Archived clearing | 300,000 | 0 | 0 | 0 | 0 |
| Net position | 3,800,000 | 3,600,000 | 3,600,000 | 3,600,000 | 3,600,000 |

These columns reconcile the **active ledger** after each export. CSV is a transaction ledger and omits account balances by design. JSON contains the account amounts. The SQLite copy matched all table checksums outside the backup metadata table. Every active table hash matched through export, cancellation, simulated disk full, an overlapping request, and database reopen. A legitimate income of one paisa posted while the picker was pending stayed in the active ledger. The earlier snapshot still contained exactly six transactions. No real financial data was used.

## Build 86 follow-up

Partner data remains isolated from the personal ledger. The live synthetic protocol test compared exact byte payloads in both slots and preserved the prior snapshot after interruption. This test did not use the Android ledger. This change adds no database migration or installer code. Exact before/after/restart reconciliation for an Android in-place upgrade remains pending on devices and compatible signed APKs.

## Credit card billing feature

Billing separates the existing card liability using estimates. The SQLite fixture reconciles statement close, payments and purchases to zero paise. Closing a statement creates no transaction and leaves the card, payer, opening balances, net worth and available credit unchanged. [Exact reconciliation fixture](CREDIT_CARD_BILLING_TEST_REPORT.md)
