# Independent profiles: takeover audit, 9 December 2026

This audit continues the independent-profile milestone from the previous agent. It records what was verified, what changed, and what remains blocked. Historical financial data is not migrated, copied or assigned.

## 1. Repository state at takeover

| Item | Value |
| --- | --- |
| Repository | `SaiSurya-06/MoneyManager-App` |
| Branch | `feature/independent-financial-profiles` |
| Head at takeover | `4b3df65` (Run Android profile gate for provider changes) |
| Previous handover baseline | `a843671` (IP-AUTH-001 milestone) |
| Production branch | `main` at `be70fbf` (Build 117 promotion) |
| Working tree | Clean; no uncommitted local changes |

The remote branch is ten commits ahead of the handover baseline. The previous agent continued after writing the handover: it extended the Android integration test, corrected the PIN retry state, guarded scoped provider loads after disposal, and widened the workflow trigger. The handover text is therefore older than the branch.

## 2. Android integration workflow — run `48242072659`

The handover reported this run as an unresolved failure. It is resolved on the branch.

| Run | Commit | Conclusion | Meaning |
| --- | --- | --- | --- |
| 48242072659 | `77e242d` | Failure | Handover failure; first version of the gate |
| 48243322445 | `30f73d1` | Failure | PIN failure text shown before input was ready |
| 48244358666 | `1298185` | Failure | Extended isolation and lifecycle coverage |
| 48245425619 | `a856561` | Failure | PIN input dismissed before retry state |
| 48246146625 | `e287292` | Failure | Test reopened input before retry |
| 48246722489 | `a2bec95` | Failure | Test used synchronous input controls |
| 48247551067 | `70dd981` | Failure | Wrong-PIN and restart checks split |
| 48248828884 | `20784f2` | Failure | Keyboard dismissed before form taps |
| 48249862746 | `c294b32` | Success | Scoped preset loads guarded after disposal |
| **48249990512** | **`4b3df65`** | **Success** | Current head; all workflow steps passed |

### Root cause classification

Evidence available without repository admin rights: run conclusions, job and step conclusions, check-run annotations, and the source diff of `77e242d..4b3df65`. The raw job log and the artifact zip need repository admin rights, so they were not downloaded. The failing expectation was therefore reconstructed from the fix series and the green rerun, not read from the log.

The failure was **not** an authentication-logic or secure-storage failure. The checklist step "Test profile authentication on emulator" exited with code 1, and the subsequent fix series changed only the Android test harness plus one retry-state presentation path:

1. **Widget-driver synchronization.** The first test drove text entry through `testTextInput.hide()`, `showKeyboard()` and `enterText()` while the on-screen keyboard covered the submit buttons on the `pixel_6` profile. Taps missed or the field was rebuilt between focus changes.
2. **Retry-state ordering.** `_unlock` cleared the PIN field and published the failure text before the asynchronous PIN check had released the busy state, so the test read a stale or disabled field after a wrong PIN.
3. **Over-broad single test.** The wrong-PIN assertion and the process-restart assertion shared one uninterrupted UI sequence, so one intermediate failure hid the rest.

The fix kept the assertions and added no timeout suppression: the test now unfocuses before taps, uses synchronous `enterText`, splits the flows, and the shell unfocuses and clears the field before it shows the failure and re-enables the input. Run 48249990512 passes with the same assertions, so this is a confirmed harness and presentation fix, not a skipped test.

## 3. Verification added by this takeover

The integration workflow proved PIN, secure-storage and SQLite isolation, but the flagged profile APK itself was not installed and launched in a gated check on this branch. `scripts/android-profile-launch-check.sh` now performs, on the Linux KVM emulator:

- APK installation of `com.example.money_manager.profile.authfix`, built with `INTERNAL_INDEPENDENT_PROFILES=true`.
- Cold launch after `force-stop`, with a check for every startup marker up to `first_frame_rasterized`.
- Warm launch from the background, with screenshot and UI hierarchy capture.
- Process restart after `force-stop` with a fresh log buffer and the same startup-marker check.
- Screenshot brightness checks for all three launches.
- Application crash and ANR classification, separate from emulator system ANR classification.

The new `profile-launch` job in `android_profile_integration.yml` builds, verifies and runs this check and uploads `build/android-profile-launch/` plus the APK with its SHA-256 and signer metadata. The existing `android_launch_smoke.yml` keeps its default arguments, so its behavior is unchanged.

### Verified result, commit `389fca1`

| Workflow | Run | Result |
| --- | --- | --- |
| Android profile integration | [48281437965](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48281437965) | Success: `profile-auth` and `profile-launch` both passed |
| Flutter CI/CD | [48281438128](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48281438128) | Success: analysis, Flutter tests, Node snapshot tests, debug APK metadata |

The `profile-launch` job built and verified the flagged APK (`com.example.money_manager.profile.authfix`, version `1.1.3`, code `200011`), then passed installation, cold launch, warm launch and restart on the API 34 x86_64 emulator. It also uploaded `MoneyManager-profile-launch-48281437965` with the startup logs, three screenshots, UI hierarchies, APK, SHA-256 file and signer metadata.

The APK checksum and signer fingerprint are inside that artifact (`app-profile.apk.sha256`, `app-profile.apk.metadata.txt`). They are not in the public run API, so this report does not restate them.

## 4. Implementation matrix

| Area | Implementation | Automated evidence | Status |
| --- | --- | --- | --- |
| UUID registry, per-profile SQLite, lease and revocation | Present | `profile_foundation_test.dart` (30 tests) | Implemented and verified by unit tests |
| PIN enrollment, retry state, lockout | Present | Widget and PIN tests; Android gate | Implemented; Android gate green |
| Session expiry, background lock, biometric binding | Present | Session lifecycle tests | Implemented and verified by unit tests |
| Scoped accounts, transactions, categories, budgets, snapshots | Present | Bound-DAO and provider tests | Implemented and verified by unit tests |
| Encrypted same-UUID backup and restore | Present | Backup, tamper and rollback tests | Implemented; no user-facing route |
| Partner Sharing local isolation | Present | Local scoped tests, Node protocol tests | Partially verified; two-room network test blocked |
| Widget mask and notification suppression | Present | Source review and unit checks | Partially verified; no Android widget test |
| APK install, cold/warm launch, restart | Added by this takeover | `profile-launch` job, run 48281437965 | Verified on emulator |
| Full financial screens (dashboard, ledger, cards, Money Map, reports) | Not exposed in the internal shell | Scoped DAO tests only | Incomplete: route activation not approved |
| Historical migration | Not started | None | Blocked by approval |

## 5. Remaining blockers

1. **Route activation.** The internal shell still exposes only profile authentication and read-only scoped counts. Each financial screen needs a reviewed scoped data path and navigation isolation before activation. This is a product and technical review gate, not an automated-test gate.
2. **Two-room Partner Sharing.** Needs a live Apps Script deployment and two rooms. Not authorized here.
3. **Physical device.** Biometric hardware, same-device performance, production-signed upgrade and final UAT need the owner's device.
4. **Golden image.** The 0.29% `PremiumErrorWidget` mismatch reproduces on the unchanged baseline `7a9c90b` on this runner. The test already skips pixel matching on CI. The golden was not updated.
5. **Historical migration.** Remains blocked until explicit owner approval.

## 6. Gate decision

Gate 1C-F remains **NO-GO** for production. The branch is safe to build as an internal candidate: production activation stays disabled, the internal package keeps its separate application ID, and no historical data is touched.
