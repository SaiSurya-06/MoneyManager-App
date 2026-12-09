# Physical Android UAT checklist

Status: **OPEN — the internal candidate is ready; no physical device is connected to this workspace.**

## Internal candidate

| Item | Value |
| --- | --- |
| Artifact | [MoneyManager-profile-launch-48281437965](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48281437965/artifacts/16272113627) |
| File | `app-profile.apk` |
| Package | `com.example.money_manager.profile.authfix` |
| Launcher label | Money Manager PIN Test |
| Version | `1.1.3` (code `200011`) |
| Source commit | `389fca1` |
| Signer and checksum | Inside the artifact: `app-profile.apk.metadata.txt`, `app-profile.apk.sha256` |

Install beside the production app. If Android reports a signature conflict, uninstall only `com.example.money_manager.profile.authfix` and retry; do not remove the production package. Do not enter real financial data: this shell exposes profile authentication and a read-only scoped summary only.

Automated evidence on this commit: cold launch, warm launch, restart, screenshot brightness, crash and ANR classification passed on an API 34 x86_64 emulator. PIN enrollment, destination PIN rejection, idle expiry, background lock, secure-storage persistence and UUID SQLite isolation passed in the same workflow. A debug or profile APK result does not replace the checks below.

## Checks for the owner

- [ ] Cold launch shows a usable first frame; attach the `MoneyManagerStartup` logcat lines and any crash or ANR trace.
- [ ] Create two UUID profiles, enroll separate PINs, switch, and reject the wrong destination PIN.
- [ ] Reject an empty or short PIN with the message `Enter your 4–16 digit new PIN.`
- [ ] Verify the five-attempt lockout still blocks PIN entry.
- [ ] Verify biometric re-unlock works only for the same profile, and that it fails after a PIN change.
- [ ] Leave the app idle for five minutes, then confirm the finance summary is gone and PIN is required.
- [ ] Background and foreground the app; confirm the summary stays hidden until authentication.
- [ ] Force-close and relaunch; confirm profiles persist and only the authorized ledger opens.
- [ ] Confirm the home-screen widget shows no amount while the profile is locked.
- [ ] Report PIN response time, launch time and any visible jank against Build 119.

## Not yet available for device testing

Full financial screens (dashboard, ledger, transfers, credit cards, Money Map, reports), backup and restore UI, exports, Partner Sharing and settings are not reachable in this candidate. They stay blocked until their scoped routes are reviewed and activated. Historical data migration remains blocked until explicit owner approval.
