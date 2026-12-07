# Performance baseline

Source baselines: production Build 117 at `be70fbf`, Gate 1 Build 118 at `493a2b1`. Gate 1 UAT: 45/46 passed; the one reported failure is application-wide scrolling/navigation lag. Build 118 was a debug APK. The same device, data, refresh rate, and conditions were not available for profile-mode comparison.

Both exact-source ARM64 profile APKs built and passed package/signature metadata checks in GitHub Actions run `47825824600` (`MoneyManager-build117-arm64-profile`, `MoneyManager-build118-arm64-profile`). They have separate CI debug signers; use an isolated `.profile` installation and restore the same test dataset for comparison. No physical-device timings were collected.

The Build 119 ARM64-only profile APK built and passed package, version, signer and ABI checks in Actions run `47827264434` (`MoneyManager-build119-arm64-profile`). The Android package ID is `com.example.money_manager.profile`, version code 119, version name 1.1.3. Its signer fingerprint is `0a9edff7aac773de373a6a1c95031366b3c4955d432a42e56c99659a07d9e134`, distinct from the production signer. Build 117 and 118 profile CI signers also differ from it. No device timing was inferred from these builds.

The final candidate's optional emulator smoke run `47827264295` was cancelled during emulator boot and captured no app startup evidence. Physical-device startup and responsiveness remain untested.

| Metric | Build 117 profile | Build 118 profile | Build 119 candidate | Device / method |
| --- | --- | --- | --- | --- |
| Cold startup to PIN | BLOCKED | BLOCKED | BLOCKED | Same physical Android device, Flutter DevTools/Perfetto |
| Warm startup | BLOCKED | BLOCKED | BLOCKED | Same device and dataset |
| Login and dashboard readiness | BLOCKED | BLOCKED | BLOCKED | Frame timeline plus wall clock |
| Navigation P95 | BLOCKED | BLOCKED | BLOCKED | Repeated route transitions |
| Touch feedback P95 | BLOCKED | BLOCKED | BLOCKED | Perfetto input-to-frame trace |
| Build/raster P50/P95/P99 | BLOCKED | BLOCKED | BLOCKED | Profile build DevTools; opt-in `PERF_TRACE` aggregates |
| Memory/CPU long session | BLOCKED | BLOCKED | BLOCKED | DevTools/Android profiler |
| Monthly SQL, 100k synthetic host rows | 22.489 ms old predicate | 22.489 ms old predicate | 0.489 ms indexed range | Linux SQLite in-memory median of five; query only |

The SQL line is a controlled query comparison using the prior and optimized predicates on the same synthetic database; it does not claim measured APK times. Percentage query improvement on that host fixture: 97.83%. All device percentages are **BLOCKED**. `scripts/benchmark_sqlite_date_query.py` prints query plans and medians for 100 through 100,000 rows.
