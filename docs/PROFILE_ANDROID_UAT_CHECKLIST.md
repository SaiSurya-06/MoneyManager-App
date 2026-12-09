# Internal independent-profile financial UAT checklist

Use only the consolidated internal profile APK from the latest green Android profile
integration run. Do not install it over the production application. It has a
separate application ID and a separate data directory.

This checklist covers the checks that need a physical device. Automated CI already
covers profile creation, PIN entry, wrong PIN rejection, profile switching, screen
isolation, restart persistence, cold/warm launch and balance reconciliation.

## Setup

1. Install the APK. Confirm the launcher label is "Money Manager PIN Test".
2. Create profile A with PIN 1379 and profile B with PIN 8642.
3. In each profile add one account and one income transaction.

## Device checks

1. Unlock profile A. Confirm the banner shows "Profile: A" and the dashboard shows
   only profile A totals.
2. Open Ledger, Accounts, Money Map and More. Confirm only A data appears.
3. Create an account and a transaction in A. Confirm the balance changes by the
   exact amount.
4. Tap Switch. Confirm the app returns to the profile list and A data disappears.
5. Enter A's PIN for profile B. Confirm B does not open and the PIN error appears.
6. Unlock B with 8642. Confirm the banner shows "Profile: B" and A data is absent.
7. Put the app in the background, wait five minutes, return. Confirm it is locked.
8. Enable biometrics on the device and confirm re-unlock of the same profile.
9. Force-stop the app. Reopen. Confirm both profiles and their data survive.
10. Open Settings. Confirm backup, delete and switch-user controls are absent, and
    that name, currency and theme changes are saved.
11. Confirm no notification or widget shows an amount while a profile is locked.
12. Check for a crash or frozen screen during steps 1 to 11.

## Result

Record pass or fail for each step, the device model, the Android version and the
APK version code. A failure blocks release candidate acceptance.
