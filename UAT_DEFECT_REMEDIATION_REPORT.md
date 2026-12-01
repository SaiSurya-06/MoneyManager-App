# Failed UAT remediation

## Manual evidence supplied on December 1, 2026

| Screenshot | Observation |
| --- | --- |
| Settings | A SQLite export attempt displayed the generic storage-and-retry message. The message identifies a caught operation failure. It does not identify storage as its cause. |
| December Money Map | Planned income ₹20,000, monthly spending budget ₹11,000, zero eligible spending, and the previous Safe to Spend card showed ₹0.11. |
| December 12 detail | A future date showed ₹354.84, a finalized carry-forward row and two handles. |

The screenshots contain no package version, signing fingerprint, Git SHA, device API level, destination, or SQLite engine version. The topic and labels match code in the stabilization branch. The exact installed artifact remains unverified. Development started from the latest remote `fix/production-stabilization` at `16a491f`.

## Current status

- **BUG-006 — Reopened.** Snapshot and platform handoff stages report separate failures. An orphaned category fixture reproduced the previous validation gate and now passes on the copy. An irrecoverable account reference still blocks export. The actual Android exception and physical Save, Share and Drive acceptance are uncollected, so this issue stays open.
- **BUG-004-A — Fixed — Awaiting Verification.** The daily calculator already started each month at zero. The prior model still exposed terminal carry, dropped expenses entered for future dates from the monthly total, and could project stale planning fields while changing months. The candidate keeps signed carry inside the month, clears stale state and reports historical variance separately.
- **BUG-004-B — Fixed — Awaiting Verification.** The previous card displayed an analytics estimate based on money left, essentials and remaining days. The replacement reads today's remaining allowance from the same calculation as the calendar. For the UAT December 1 fixture, an ₹11,000 budget and zero spending gives ₹354.84 available that day.
- **Signing — Blocked.** Existing production signing incompatibility remains a separate issue.

See the [verification matrix](REGRESSION_TEST_REPORT.md), [export report](DATABASE_EXPORT_RESTORE_REPORT.md) and [month rules](MONTHLY_BUDGET_BUSINESS_RULES.md).
