# Android launch black-screen investigation

Status: **phone root cause unresolved**. The user's reported symptom was an immediate black screen on launch. The feature-branch emulator did render the profile setup screen; it did not reproduce a persistent black Flutter screen.

Gate 1C-E adds stage markers at native activity creation, engine/plugin registration, Flutter binding, `runApp`, first framework frame and first rasterized frame. The feature-branch emulator smoke workflow records `am start`, logcat, a UI hierarchy and a screenshot; it fails on fatal errors, missing frame markers or a near-black central screenshot. The check polls for a real frame and does not delay launch artificially.

In smoke run `48110735827`, native activity creation, engine plugin registration, Flutter binding, `runApp`, first framework frame and first rasterized frame all appeared in logcat. The first framework frame was logged at 17:01:53 and rasterization at 17:02:04. The captured screenshot shows the Money Manager profile setup form behind a “System UI isn't responding” Android dialog. `am start -W` timed out; `uiautomator dump` returned no root, causing the job to fail before its explicit checks. The [smoke evidence](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48110735827/artifacts/16191039814) preserves the screenshot and logs. The capture script now treats UI hierarchy collection as optional so it can complete its other checks if this emulator error recurs.

The CI APK build proves packaging, and this emulator run proves one Flutter frame rendered. Neither establishes a fix for the user's ARM64 phone. Obtain affected-device logcat and screenshot to identify the phone-specific cause; do not claim the reported black screen is fixed.
