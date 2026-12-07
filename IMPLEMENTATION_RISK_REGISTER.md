# Implementation risk register

| Risk | Gate 1 handling | Status |
| --- | --- | --- |
| A destructive category action cascades to financial records | Impact guards, explicit confirmation, archive default and a transactional removal. Reconciliation and simulated rollback are tested. | PASS |
| Ambiguous ownership in legacy shared ledgers | Credential profiles do not own financial rows. Isolating categories without a wider ownership model could misassign historic records. A later approved ownership design is required to meet this criterion. | BLOCKED |
| Formerly incorrect category IDs in production | Preserve current records. Recover only from independently verified backups or category change evidence. | BLOCKED |
| Budget merge changes historical limits | Refuse same-month budget collisions and allow archive to retain both. | PASS |
| Golden and slow security checks | Compare candidate results with a clean Build 117 baseline under the same runner. Keep the reference untouched. | FAIL |
| Production upgrade and signing | Candidate verification requires an authorized production-equivalent signing key and Android device or emulator with the published version installed. | BLOCKED |
| Android accessibility and performance | Flutter verifies layout and semantics on host. Physical-device accessibility, startup, and performance remain manual checks. | NOT TESTED |
