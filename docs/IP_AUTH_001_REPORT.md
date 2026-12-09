# IP-AUTH-001 — Independent profile PIN authorization

Branch: `feature/independent-financial-profiles`. Starting commit: `6cc8bf9`. Affected internal APK: `1.1.3` code `200006`, package `com.example.money_manager.profile`. The production application remains unmodified and independent profiles remain disabled there.

Validated source commit: `11cd01d`.

## Evidence and root cause

The product owner reported that Surya and Rama could be created and listed on an iQOO Z6 (Android 14), but entering a four-digit destination PIN left the selected profile locked with `Bad state: PIN authorization failed or revoked`. No physical-device logcat or secure-storage trace was supplied. That old exception combined two different causes: a rejected PIN and a revoked authorization generation. It cannot by itself prove which occurred on the phone.

Source review found a reproducible enrollment race in `ProfileInternalTestShell._create`: it read the name, awaited `ProfileRegistry.createEmpty`, and only then read the mutable, shared PIN controller for `UuidProfilePinAuthenticator.enroll`. While registration was pending, the UI still accepted edits and another Create tap. In a controlled widget test, changing the field before the delayed registry returned stored the later PIN under the first profile's UUID; its intended PIN failed verification. The test failed on the old implementation and passes after the fix. This is a confirmed source defect consistent with the reported sequence of creating two profiles. The exact cause of the owner's original phone failure remains unconfirmed without device evidence.

The UUID credential key uses `profile-pin-v1-<uuid>-<slot>` and a per-UUID active pointer in Android secure storage. Enrollment stages a salted PBKDF2-SHA256 verifier and reads it back before activation. The registry stores metadata and credential readiness, not PIN hashes; finance SQLite files are UUID-scoped. Deterministic tests verify two different PINs, wrong-profile rejection, lockout, credential change, and verification after registry/session restart using persisted test secrets. Android Keystore behavior on the iQOO Z6 cannot be observed from this workspace. The profile APK has a separate application ID and disables Android backup. No credential, ledger or database was deleted or migrated.

Session unlock revokes the previous capability, verifies the destination PIN, checks its generation and profile state, then issues a UUID-bound capability. Background/foreground, expiry, in-flight revocation and database-lease tests remain in the suite. A transient Android `inactive` event during PIN hashing previously revoked an already locked shell's request; the UI now locks immediately when financial content is visible and defers revealing a successful result until resumed. `paused`/`detached` still revoke the request. The UI test exercises this focus transition.

## Fix

- Capture the new-profile name and PIN before the first await; use separate new-profile and destination PIN fields.
- Disable profile edits and duplicate submissions while creating or authenticating. Validate empty or malformed PIN entry before calling the authenticator.
- Show selected profile, progress, and nearby plain-language errors. Clear stale errors on input, selection and new attempts.
- Distinguish invalid PIN, interrupted authorization and unavailable ledger in the session API while keeping invalid PIN and lockout behavior unchanged. Diagnostics record only operation outcomes, never PINs, hashes, credentials, UUIDs, capabilities or financial data.
- Keep financial information hidden on lock/background and while an authorization result waits for foreground focus.

Existing profiles and credentials are preserved. If an earlier race enrolled a PIN different from the one intended, the stored verifier cannot be silently changed or bypassed; the user must authenticate with the PIN actually enrolled. This build does not reset or delete those profiles.

The accepted `200006` APK used a runner-generated debug signing key. The new candidate uses package `com.example.money_manager.profile.authfix` and launcher label “Money Manager PIN Test” so it can install beside both `com.example.money_manager.profile` and production `com.example.money_manager` without deleting Surya, Rama, or their databases. It is a new test sandbox: existing profiles remain in the earlier test app and are not copied into the new one. An in-place update of the earlier `.profile` package is not offered because its signing key cannot be assumed compatible. The new candidate still requires the explicit internal compile-time flag and leaves production activation disabled.

## Verification and decision

Focused tests cover the former enrollment race, immediate unlock, two profiles with different PINs, empty and wrong PIN handling, repeated switching, stale errors, duplicate-submission blocking, same-profile biometric re-unlock, cross-profile biometric rejection, transient focus loss, and restart persistence. Existing tests cover five-attempt lockout, capability expiry/revocation, profile database isolation and zero-paise financial reconciliation. Physical Android authentication with the replacement APK is still pending. **GO for controlled internal PIN UAT; NO-GO for production activation or subsequent gates until the product owner confirms manual Android UAT.**

Manual UAT on iQOO Z6 requires no computer: download the new artifact ZIP on the phone, extract and open `app-profile.apk`, and allow installation from that source if Android asks. Confirm the launcher shows “Money Manager PIN Test”; keep the old “Money Manager Profiles (Internal)” app installed. In the new test app, create Surya with a known four-digit PIN, unlock Surya immediately, lock, create Rama with a different known PIN, and verify each profile accepts only its own PIN. Close and reopen the app and repeat both unlocks. Check the empty-PIN message, wrong-PIN message, profile switching, and the five-attempt lockout with synthetic PINs. Record a screenshot of any failure without showing the entered PIN. Do not enter real financial data. Quantitative performance and Android Keystore persistence remain unverified until this UAT.

## Validation and APK

- `flutter pub get --enforce-lockfile`: pass.
- Focused widget tests: 3 pass. UUID credential restart test: pass. The complete local Flutter run recorded 225 passes and one pre-existing golden-image difference (0.29%, 1,497 pixels) from this workspace. No golden reference was changed.
- Node snapshot tests: 3 pass.
- [CI run 48240223210](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48240223210): pass on `11cd01d`, including `flutter analyze --no-pub --fatal-infos`, full Flutter suite, Node suite and debug APK verification. Local static analysis could not start because this workspace's Dart SDK lacks `analysis_server.dart.snapshot`; the CI analyzer result is the authoritative check.
- [ARM64 candidate run 48240254840](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48240254840): pass on `11cd01d`. Download [artifact 16253558712](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48240254840/artifacts/16253558712). The ZIP contains `app-profile.apk` (61,120,912 bytes), version `1.1.3` code `200008`. SHA-256: `4ae795cfdef29a0dc28d77608e2e762302c7698ab4a73a0d395b9afc05c559c5`. Signer SHA-256: `ad9cfe2249d6168b4d1795c4e05a057100b41d2d6b20e7b4e57cacc710263689`; APK signature v2 verified. The Flutter engine is ARM64. The workflow retains the artifact for 14 days.

The old `200006` APK signer SHA-256 was `10cdffbc398b83f3dacb152ac542b90bd3bafc5f924c55842faea7a15dd50f7f`, different from the new signer. An in-place installation over `com.example.money_manager.profile` would fail Android signature verification. The new package ID installs alongside it and preserves its data. The production package `com.example.money_manager` is also separate.

Changed-file inventory: `.github/workflows/profile_candidate_arm64.yml`, `android/app/build.gradle`, `android/app/src/profile/AndroidManifest.xml`, `lib/core/profiles/internal_profile_app.dart`, `lib/core/profiles/profile_foundation.dart`, `lib/core/profiles/profile_internal_test_shell.dart`, `test/unit/profile_foundation_test.dart`, `test/unit/profile_internal_auth_test.dart`, and this report.
