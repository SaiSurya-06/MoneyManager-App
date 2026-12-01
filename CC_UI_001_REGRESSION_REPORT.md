# CC-UI-001 regression and release report

## Baselines

Accepted Build 88 is commit `5b70bddbfd151b3fc35567ea59d385c48fbf7edc`. Its 127 Flutter tests passed, and the release owner accepted Partner Sharing and App Updates removal on Android. Build 89 is commit `f82a3ad4bbdd833a4a5b13652a87cfc6d8efc32a`. Its 139 Flutter tests and three Apps Script tests passed. The release owner confirmed that billing configuration worked and reported the Accounts overview gap. [Build 88](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/46702347438) · [Build 89](CREDIT_CARD_BILLING_TEST_REPORT.md)

The follow-up changes account tile rendering, the overview layout, and the calendar boundary shared by the overview and details. Both screens use the same existing billing provider and service. Configured cards expand to a full-width row, with the original grid retained for other cards where space allows. A midnight or app-resume refresh switches the date used for estimates. The configured tile labels total liability explicitly, retains available credit and utilization, and uses the oldest unpaid due date. Each segment uses the total limit as denominator. At over-limit balances the graphic stops at the limit, while the amounts, signed remaining limit and utilization text retain their values. A missing or invalid limit leaves the billed and unbilled values visible and suppresses the ratio. Legacy and partner tiles retain their existing summary behavior.

## Consolidated status

| Status | Issue or evidence |
| --- | --- |
| Fixed and verified | The HSBC host widget fixture matches ₹11,655.99 remaining, ₹55,461.00 billed due December 5, 2026, ₹34,883.01 unbilled, ₹90,344.01 outstanding, and 89% utilization. Rendered bar widths relative to the limit are 54.37% red, 34.20% golden yellow, and 11.43% neutral. |
| Fixed and verified | The existing billing service reconciles card balances and settlement counterparties to zero paise. Provider regression covers purchases, settlements, refunds, edited transaction dates, schedule changes and statement closure. The Accounts overview and card details consume the same summary. |
| Fixed and verified | Host layout and semantics tests cover light/dark themes, 320 logical pixels, 2× text, legacy/mixed grids, zero outstanding, credit balances, invalid limits and over-limit amounts. |
| Fixed and verified | Existing regression tests cover schema upgrades, legacy backups, SQLite/JSON round trips, CSV behavior, read-only exports, balance integrity, Money Map monthly independence and spending, authentication and Partner Sharing privacy and protocol integrity. No billing engine, ledger, database, backup, Money Map or Partner Sharing code changes were made for CC-UI-001. |
| Fixed and verified | App Updates removal remains in the accepted history and the feature source has no custom installer surface. |
| Fixed awaiting UAT | CC-UI-001 on a real Android device, including overview/detail consistency after transactions and configuration changes. |
| Open | Production release readiness remains open until candidate acceptance and separate release blockers are resolved. |
| Blocked | BUG-005 native APK upgrade compatibility remains separate. Profile APK continuity requires a compatible signer, and no authorized Android upgrade evidence is available. |
| Blocked | Production signing remains separate. GitHub returned HTTP 403 on the protected production fingerprint variable, and production publication remains on hold. The protected internal signing environment could not be accessed from this session, so the ordinary development-signed Profile candidate was selected. |
| Not tested | Candidate Android launch and login timings, frame performance, TalkBack, on-device backup/restore and fresh two-device Partner Sharing including both directions. Build 88 device results are historical baseline evidence. |

[Billing rules](CREDIT_CARD_BILLING_BUSINESS_RULES.md) · [Build 89 reconciliation](CREDIT_CARD_BILLING_TEST_REPORT.md)
