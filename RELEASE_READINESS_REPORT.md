# Release readiness

## Build 92 final acceptance

Build 92 is functionally accepted by the repository owner. Production remains on hold. The historical notes below predate sign-off. [Owner sign-off](BUILD_92_UAT_SIGN_OFF.md) · [Branch audit](BRANCH_INTEGRATION_AUDIT.md) · [Signing and upgrade](ANDROID_UPGRADE_COMPATIBILITY_REPORT.md)

**Hold production publication.** The signer mismatch between the actual Build 28 and Build 63 APKs is confirmed. Continued in-place installation from the retired signer has no verified secure path. A controlled migration requires source-side export and independent destination restore trials, plus explicit release-owner approval.

| Issue | Status | Release evidence still needed |
| --- | --- | --- |
| BUG-001 | Fixed — Awaiting Verification | Android cold, warm and PIN timing with median and P95, plus biometric and offline checks |
| BUG-002 | In Progress | Device profiling across dataset sizes and reproduction of the reported freeze paths |
| BUG-003 | Fixed — Awaiting Verification | Two isolated Android devices, production-like endpoint and supported peer versions |
| BUG-004 | Fixed — Awaiting Verification | Light/dark, dynamic text, TalkBack, and phone-width device sweeps |
| BUG-005 | Blocked | Secure migration approval and witnessed APK install and data-preservation test |
| BUG-006 | Fixed — Awaiting Verification | Android storage, backup/restore of migrated data, legacy SQLite fallback, and Drive |

The repository includes the [root cause analysis](ROOT_CAUSE_ANALYSIS.md), [performance report](PERFORMANCE_OPTIMIZATION_REPORT.md), [partner sync report](PARTNER_SYNC_REMEDIATION_REPORT.md), [Money Map captures](MONEY_MAP_UX_REDESIGN_REPORT.md), [APK inspection](ANDROID_UPGRADE_COMPATIBILITY_REPORT.md), [SQLite export evidence](DATABASE_EXPORT_RESTORE_REPORT.md), [regression matrix](REGRESSION_TEST_REPORT.md), and [financial reconciliation](FINANCIAL_DATA_INTEGRITY_REPORT.md).

The protected signing workflow is configured for an internal candidate without publication. No approval to publish or execute a migration was supplied.

## Failed Android UAT follow-up

Keep production on hold. The backup failure remains **Reopened** until Android Save and Share can be verified on the tested installation and the restored ledger reconciles. The month and daily metric updates are **Fixed — Awaiting Verification** pending phone UAT. Signing compatibility remains **Blocked** independently. [UAT remediation report](UAT_DEFECT_REMEDIATION_REPORT.md)

## Build 80 follow-up decision

**Hold production publication.** BUG-007 requires exact before/after/restart reconciliation on the affected Android installation for Save and Share. The original observed account change remains unconfirmed. Device performance targets and UX acceptance remain open. The signing incompatibility is an independent blocker. CI produces isolated debug and profile candidates for UAT.

## Build 86 follow-up

**Production publication remains on hold.** BUG-003 remains open pending the original Android incident trace and two-device acceptance. The authorized live deployment passed synthetic protocol verification. BUG-005 remains blocked on protected signer provisioning and witnessed native Android upgrades with exact financial reconciliation. CR-001 removed the app-specific update flow. Release publication additionally requires the `ANDROID_RELEASE_PUBLICATION_ENABLED` variable to be set to `true` in the protected production environment after approval. [Upgrade evidence](ANDROID_UPGRADE_COMPATIBILITY_REPORT.md)

## Credit card billing candidate

Production publication remains on hold. The isolated Profile candidate is for card creation, schedule edits, billing and settlement checks, larger text, and partner privacy UAT. The separate production signing and native Android upgrade blockers still require owner verification. [Credit card billing test report](CREDIT_CARD_BILLING_TEST_REPORT.md)

## CC-UI-001-A

Production remains on hold. Candidate Android bar rendering and the three remaining UAT scenarios require device acceptance. BUG-005 and production credential verification remain separate release blockers. [Candidate evidence and isolated UAT instructions](CC_UI_001_REGRESSION_REPORT.md)

## Production release checklist after Build 92 sign-off

- [x] Owner-executed Android functional UAT accepted. Credit-card scenarios 11/11 and application regression 15/15.
- [x] Build 92 CI green. 164 Flutter tests and three Apps Script tests.
- [x] APK inventory and native-upgrade compatibility audit. All 30 currently attached production APKs measured.
- [x] Main/stabilization/feature ancestry and non-mutating merge simulation. Accepted tree preserved.
- [ ] Owner approves the integration plan and reviewed merge to main. Refresh refs and rerun CI at the approved SHA.
- [ ] Owner confirms custody of the Build 63-compatible production certificate and protects production deployment approvals. Keep publication disabled.
- [ ] Owner provisions stable internal environment credentials or confirms its status separately.
- [ ] Restricted production-signed Release candidate generated after both integration and signing approval. Inspect package ID, increasing code, signer and checksum.
- [ ] Real-device upgrades pass on synthetic data, including Build 63 to candidate and a successive signed pair. Reconcile to zero paise before, after and after restart.
- [ ] Owner completes production-signed Release APK UAT and approves publication separately. Verify the public artifact before any distribution.

| Tracking item | Current state |
| --- | --- |
| CC-UI-001 and CC-UI-001-A | Closed as owner-verified functional UAT. [Issue #14](https://github.com/SaiSurya-06/MoneyManager-App/issues/14) |
| BUG-005 | Blocked on matching signing identity and actual Android data-preserving upgrade evidence. [Issue #12](https://github.com/SaiSurya-06/MoneyManager-App/issues/12) |
| Signing and stable internal environment | Awaiting protected owner configuration. [Issue #15](https://github.com/SaiSurya-06/MoneyManager-App/issues/15) |
| Golden screenshot | Reproducible historical host mismatch. Reference correction remains a separate review. [Issue #13](https://github.com/SaiSurya-06/MoneyManager-App/issues/13) |
