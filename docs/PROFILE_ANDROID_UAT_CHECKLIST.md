# Physical Android UAT checklist

Status: **BLOCKED — no physical device connected to this workspace.** Use the separate `.profile` application ID and verify its signer before installation; do not overwrite the production package.

- [ ] Cold launch shows a usable first frame; attach `MoneyManagerStartup` logcat, screenshot and any crash/ANR trace.
- [ ] Create two UUID profiles, enroll separate PINs, switch and reject the wrong destination PIN.
- [ ] Verify five-attempt lockout, PIN change, biometric same-profile re-unlock and secure-storage persistence.
- [ ] Lock after five minutes without touch and protect background/foreground transitions.
- [ ] Restart and confirm only the authorized database opens and balances persist.
- [ ] Exercise account, transaction, transfer, split, category archive/reassignment, credit-card, Money Map and recurrence flows with overlapping IDs.
- [ ] Reconcile per-profile counts, balances, liabilities and net worth to zero paise.
- [ ] Verify widget masking and no cross-profile notification content.
- [ ] Exercise encrypted backup/restore, report open/share/cleanup and two Partner Sharing rooms after those routes are approved.
- [ ] Measure PIN response, dashboard load, navigation, ledger/Money Map scrolling, touch response and frames against Build 119.

A debug/profile APK or emulator screenshot does not close this checklist.
