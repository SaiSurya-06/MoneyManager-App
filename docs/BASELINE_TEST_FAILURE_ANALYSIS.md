# Baseline test failure analysis

The original Linux local full-suite run at unchanged baseline had 168 passes and three failures. Gate 1 later had 189 passes and the same three failures. Both are recorded in `AUTOMATED_TEST_REPORT.md`. Subsequent GitHub Flutter CI runs on the feature branch succeeded; the failures appear host/concurrency dependent. No assertion was weakened, test skipped, or timeout increased in this performance branch.

| Test | Expected / observed | Likely cause and production impact | Status |
| --- | --- | --- | --- |
| PremiumErrorWidget golden (`test/goldens/premium_error_widget.png`) | Reference pixels / image mismatch on local host | Renderer/font/golden host difference; no established product crash | Intermittent across hosts; investigate rendering environment before updating reference |
| Existing salted PIN sign-in (`test/unit/pin_hardening_test.dart`) | Sign-in and confirmation / 30-second full-suite timeout, isolated pass in 17 s | CPU contention with expensive PBKDF2 and parallel suite; no demonstrated auth defect | Intermittent; retain cryptographic work factor |
| Partner host invitation (`test/unit/partner_deployment_test.dart`) | Invite after selected upload / 120-second full-suite timeout, isolated pass in 43 s | Contention or asynchronous test harness issue; no demonstrated privacy defect | Intermittent; preserve upload-before-invite assertion |

The full suite has **not yet passed three consecutive times on this candidate**. GitHub CI and targeted test results must be recorded before closure. Device production impact is unverified.
