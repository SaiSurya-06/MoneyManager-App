# Implementation tracker

Gate 1 is the current scope. Gates 2–7 require explicit approval.

| ID | Requirement and dependencies | Status | Evidence |
| --- | --- | --- | --- |
| BASELINE | Verify current production source and run pinned toolchain | PASS | `c903bb7`, repository baseline audit |
| BUG-001 | Explicit category removal, historical classification and schema migration | BLOCKED | `3c7c09e`, `ff50d74`, category fix report. Ledger reconciliation and tested paths pass. Per-profile isolation is blocked by the shared ledger schema. |
| BUG-002 | Compact INR currency, full accessibility labels and narrow layout | PASS | `835a963`, four formatter and two calendar widget tests |
| MM-001 | Positive-balance recovery on the existing Money Map engine | PASS | `756fe38`, five projection tests and overview and guide widget checks |
| REGRESSION | Full Flutter suite and Partner snapshot Node suite | FAIL | Flutter 189 passed, 3 baseline failures, 0 skipped. Node 3 passed. See the automated test report. |
| ANDROID | Debug build and signed in-place UAT | BLOCKED | ARM64 debug Build 118 verified with Android build tools. Signed upgrade and manual UAT are BLOCKED. |

## Assumptions and decisions

- Start from the clean Build 117 release-promotion commit to preserve the latest production changes.
- Keep the existing shared ledger's ownership model. Historical accounts, transactions, category rows and budgets lack profile owners. Adding ownership requires a mapping and migration that covers the whole ledger.
- Keep historical misassignments intact until supported by backup evidence.
- Honor the specified lakh and crore promotion thresholds. Use the existing agenda layout for 200% text and preserve existing non-INR compact behavior.
- Stop recovery at this month's last day. Estimate zero future spending using the engine's scheduled daily allowances.

## Open blockers

- Per-profile financial row ownership needs an approved design for mapping existing data.
- The local full Flutter run has the three unchanged baseline failures.
- Signed Android upgrade and physical-device checks require an authorized candidate and test device.

## Resume here

Review the Gate 1 completion report and perform Android UAT. Reconcile the on-device upgraded ledger and resolve the profile ownership criterion before advancing. Await explicit user approval for Gate 2.
