# Gate 1C-E physical launch UAT

Source: product-owner report, 8 December 2026. Device: iQOO Z6, Android 14. Build: accepted ARM64 Profile artifact from [run 48059282756](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48059282756), artifact ID `16168606696`.

Result: **10 passed, 0 failed**. The owner reported that the APK installed beside the production app; cold launch, force-close/relaunch and post-restart launch showed a usable screen. The setup and PIN controls responded, with no persistent black screen, System UI dialog, startup freeze, crash or ANR during a five-minute session.

The functional black-screen retest passed. No physical-device logcat, startup timing, frame data or memory measurement was supplied. This UAT applies to the accepted legacy-route Profile APK, not to the newly flagged independent-profile candidate.
