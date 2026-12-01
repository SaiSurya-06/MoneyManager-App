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

## Build 83 follow-up

The updater enforces exact signer continuity for the installed production APK. Build 63 can be considered for direct upgrade only if the approved future certificate matches its measured identity and Android device testing passes. Build 28's certificate remains retired. No production signing identity was changed, no signing credentials were read or used in this change, and no production release was requested. See [legacy migration](LEGACY_USER_MIGRATION_GUIDE.md) and [update architecture](APP_UPDATE_ARCHITECTURE.md).
