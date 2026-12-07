# Gate 1 Android UAT

## PERF-002 profile comparison (Build 119 candidate)

Use one physical ARM64 Android device, record model/Android version/refresh rate, and use the same synthetic ledger backup for each build. Keep the production package installed. Profile APKs use `com.example.money_manager.profile` and a debug signing key; they cannot replace the production-signed `com.example.money_manager` package. GitHub runner artifacts can have different debug keys, so for direct in-place profile comparison build all three sources on one local machine with the same debug keystore, or reinstall **only the `.profile` test package** and restore the identical synthetic dataset before each run.

1. Check out `be70fbf` (Build 117 baseline), `493a2b1` (Build 118 baseline), and the performance branch candidate separately. Use Flutter 3.27.4, the same Android SDK and `flutter pub get --enforce-lockfile`. Build each with `flutter build apk --profile --target-platform android-arm64 --no-pub --build-name=1.1.3 --build-number=117` (then 118 and 119 respectively). Verify package, ABI, version code and signer with `aapt`/`apksigner` before installing.
2. Import the same synthetic 100, 1,000, 5,000, 10,000, 50,000 and 100,000-row datasets as device capacity allows. Confirm record counts and paise totals. Run three cold and five warm launches at each practical size, then repeat dashboard, ledger search/scroll, account/card, Money Map, report, transaction save and 20 navigation cycles. Reset background apps, power mode and thermal conditions between builds.
3. Capture Flutter DevTools Performance and Memory timelines in profile mode. For aggregate build/raster P50/P95/P99, build with `--dart-define=PERF_TRACE=true` and collect `MoneyManager.FrameProbe` log lines. Use Perfetto for touch-to-visible frame and system CPU/memory. Record first meaningful PIN screen, authenticated dashboard readiness, navigation, transaction save, frame misses and retained heap. Do not record financial names or balances in shared logs.
4. Compare Build 117/118/119 on the same device and dataset. Mark unavailable measurements BLOCKED. Confirm existing PIN and Partner Sharing behavior, all 31 accepted Gate 1 scenarios, zero-paise reconciliation differences, restart, export/restore, animations, light/dark themes and 30-minute memory stability.

The earlier GitHub software emulator screenshot showed a **system ANR**, so it was not valid app-launch evidence. The later macOS emulator job did not complete boot. Emulator results never substitute for this physical-device performance comparison.

The verified ARM64 debug candidate is `build/app/outputs/flutter-apk/app-debug.apk`. Its SHA-256 is `732c7aae5db608f7113d4084d04f230e097647afe931d7d1ad5e8d38c9e36b08`.

## Prepare the test

1. Use a dedicated device or emulator. Download the published `v1.1.3-build117` production APK from the repository's Releases page and record its version code and certificate with `aapt dump badging production.apk` and `apksigner verify --print-certs production.apk`.
   The verified Build 117 signer SHA-256 fingerprint is `be036266d1f5fec18450e0bf3d45ae31bdb87c9ef9581e4b742933718788feea`.
2. Install it with `adb install production.apk`. Prepare a controlled ledger containing a bank account, a credit card with outstanding spend, planned budgets, a recurring template, and a split transaction. Seed Food and Shopping, and record counts, per-account balances, net worth, card liabilities, and spending totals. Export SQLite and JSON backups.
3. Use an ARM64 device for the verified debug candidate. For a fresh functional candidate, use `flutter pub get --enforce-lockfile` and `flutter build apk --debug --target-platform android-arm64 --no-pub --build-name=1.1.3 --build-number=118`. Install with `adb install -r build/app/outputs/flutter-apk/app-debug.apk`. The debug application ID has the `.debug` suffix.
4. For the production upgrade check, use the existing protected local release-signing configuration and run `flutter build apk --release --no-pub --build-name=1.1.3 --build-number=118`, substituting the next authorized version code if 118 is already used. Inspect `build/app/outputs/flutter-apk/app-release.apk` with `aapt dump badging` and `apksigner verify --print-certs`, then install over the test copy with `adb install -r build/app/outputs/flutter-apk/app-release.apk`. Keep the baseline installation and its data in place. Verify package `com.example.money_manager` and its certificate before installing.

## Verify

- Unlock using the existing PIN and verify the seeded records and preferences before and after an app restart.
- Remove Shopping from both the swipe and edit-form entry points. Check counts, the exact total, the archive default and the disabled confirmation before choosing a destination. Cancel and confirm there are no changes. Archive and verify the original labels in the ledger and reports and that Shopping cannot be selected for a new transaction. Restore it, then use separate test data to try explicit and Uncategorized moves. Verify exact balances, liabilities and counts. Check a same-month budget collision is blocked.
- Create ₹1,300 of eligible spending and confirm the calendar shows ₹1.3K, with ₹1,300.00 available in details and TalkBack. Set large text to 200% on a narrow device and confirm the agenda, amounts and explanation controls remain usable.
- Use a ₹15,000 budget in a 30-day month. Create a ₹1,300 daily deficit with sufficient days remaining and verify recovery in three days at ₹200. Check a ₹1,000 deficit also requires three days, because day two reaches zero. Adjust or refund a transaction and check the estimate updates. Test month-end and verify that no recovery date goes into the next month.
- Restore the test SQLite and JSON backups on isolated test installations. Confirm category flags, counts, financial totals and transaction IDs. Verify that Partner Sharing still displays the intended category labels using test-only partner data.
- Record device model, OS, certificate fingerprints, APK codes, reconciliation results and each PASS, FAIL, BLOCKED or NOT TESTED outcome.
