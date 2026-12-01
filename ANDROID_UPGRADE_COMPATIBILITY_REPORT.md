# Android upgrade compatibility

The published artifacts were inspected with Android build-tools 34.0.0 using `aapt dump badging` and `apksigner verify --verbose --print-certs`. Build 63 also matched the published APK checksum.

| Field | Build 28 | Build 63 |
| --- | --- | --- |
| Application ID | `com.example.money_manager` | `com.example.money_manager` |
| Version name | 1.1.0 | 1.1.1 |
| Version code | 5 | 63 |
| Min / target SDK | 26 / 34 | 26 / 34 |
| Signature scheme verified | v2 | v2 |
| v3 or v3.1 verified | No | No |
| SHA-256 of signing certificate | `91104c4a2ce8535d81f74cf8e5a6d3dcbe99a9ee181d32932fc7164000b78ada` | `be036266d1f5fec18450e0bf3d45ae31bdb87c9ef9581e4b742933718788feea` |

The package and version values permit an upgrade, but the signing identity changed. With these artifacts, Android is expected to reject replacement of Build 28 with Build 63. An actual `adb install -r` result was not collected because no device was attached. The branch keeps the production package identifier and the separate debug suffix, accepts only the configured approved signing identity, rejects the retired certificate and enforces a version code higher than the known distributed baseline. A signed-build-only workflow mode produces an internal artifact and checksum under the protected release environment.

A signing lineage requires trusted key custody and depends on Android version and distribution channel. A supported store-managed signing path would need independent evidence. The former signing key was exposed and remains retired. The bare APK findings do not establish a secure lineage for this distribution. A v3 lineage, even if available through a trusted channel, would not give Android 26–27 the same rotation support.

## Controlled migration for release-owner approval

1. Retain the installed app and existing data. Establish which installed builds can create restorable backups, including customers who still have Build 28.
2. In a controlled pilot using test data, save a SQLite export outside app-private storage. Validate the actual saved file and restore it into an isolated target-signed installation. Compare transaction counts and opening and current balances in minor units. Verify local PIN setup, restart and offline access.
3. Proceed only once the source and target combination is proven and the release owner approves a written migration plan. Keep the original installation and external copy through validation wherever an isolated device allows it.

Do not direct users to remove their installed app until the export and independent restore have been verified. BUG-005 remains a release blocker.

## Profile APK audit and candidate signing

| Inspected APK | Package | Version | Android code | Certificate SHA-256 |
| --- | --- | --- | --- | --- |
| Profile 83 | `com.example.money_manager.profile` | 1.1.2 | 7 | `12c55b317c297a8caaf96760a93f47ee83d3b90a7760733ad708292220efcaea` |
| Profile 86 | `com.example.money_manager.profile` | 1.1.2 | 7 | `49a36095b3f276293df96f1f3ff53871ac104116239be6b49102351383b22b69` |

Both actual APKs verify with v2. Neither verifies with v3 or v3.1. Android cannot replace one with the other through its standard installer. Ordinary CI artifacts continue to use a development signer. The optional stable internal job signs both isolated packages with a single dedicated certificate. Adopting it establishes a new upgrade baseline. Preserve existing test installations and use a spare device or isolated Android user for the new baseline.

The repository owner can provision the dedicated PKCS12 keystore locally with `keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 3072 -validity 10000 -alias money-manager-internal -keystore money-manager-internal.p12`. Keep a secure offline copy. Configure environment `android-internal` with required reviewers and restrict it to the stabilization branch. Set secrets `INTERNAL_KEYSTORE_BASE64`, `INTERNAL_STORE_PASSWORD`, `INTERNAL_KEY_PASSWORD`, and `INTERNAL_KEY_ALIAS` using secure GitHub environment settings. Pin `INTERNAL_CERT_SHA256` from `keytool -list -v -keystore money-manager-internal.p12 -alias money-manager-internal`. Set `PRODUCTION_CERT_SHA256` to the approved production fingerprint for the separation check. Dispatch the stabilization workflow with `sign_internal_apks` enabled for two successive workflow runs. Rerunning one workflow reuses its code.

For production, an authorized owner should inspect the approved keystore using `keytool -list -v -keystore <local-keystore> -alias <release-alias>` on a controlled machine. Compare its SHA-256 with Build 63's measured digest above. When they match, configure or confirm `RELEASE_CERT_SHA256` and the existing secrets in `android-release`. Keep publication disabled. With owner authorization and the candidate on the default branch, dispatch only `build_signed_apk`. Verify the exported APK metadata, signature and checksum before installing. A mismatch means production signing compatibility remains blocked. The retired Build 28 key is excluded.

## Android acceptance still required

Use both successive Profile APKs of the same approved signer, then authorized production-signed APKs. Test normal update, mismatched signer, isolated package, downgrade, cancellation, database migration, restart and a second compatible upgrade. Document exact before/after/restart ledger counts and paise values. No approved internal or production signing credentials were used, and there are no Android installation or financial reconciliation results for this candidate.
