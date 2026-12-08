# Android launch black-screen investigation

Status: **unresolved pending emulator and physical-device evidence**. The user's reported symptom was an immediate black screen on launch. It has not been attributed to Gate 1C-C or this branch.

Gate 1C-E adds stage markers at native activity creation, engine/plugin registration, Flutter binding, `runApp`, first framework frame and first rasterized frame. The feature-branch emulator smoke workflow records `am start`, logcat, a UI hierarchy and a screenshot; it fails on fatal errors, missing frame markers or a near-black central screenshot. The check polls for a real frame and does not delay launch artificially.

The CI APK build proves packaging only. A passing x86_64 emulator check would establish one emulator cold-launch path, not a fix for the user's ARM64 phone. The root cause cannot be named without device logcat and a screenshot from the affected Android model/version. Review the smoke artifact and physical-device logcat before changing startup behavior.
