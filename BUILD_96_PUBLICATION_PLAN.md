# Publish the exact accepted Build 96 APK

## Decision and current blocker

GitHub Releases can host the existing APK byte-for-byte. The workflow on `main` has no artifact-promotion mode. Its `publish_release` path rebuilds and signs, sets the Android version code from that run number, then publishes. Dispatching it for this release would produce a different artifact. Keep that input off.

The recommended path is a **separately approved, reviewed promotion-only workflow** on the default branch. It should preserve the protections below and upload the tested APK as-is. A manual upload outside those controls would bypass them. No workflow change, tag, draft, or publication has been made.

Run #96's artifact is available at audit time. Its GitHub expiry is **9 December 2026 at 02:10 IST** (8 December 20:40 UTC). Save the signed APK, checksum sidecar, and metadata together in owner-controlled restricted storage before then. Keep the original bytes and note the run ID, artifact ID and source SHA. Store no keystore or signing credentials with it. If the Actions artifact expires, promotion must use a separately reviewed retrieval path for the retained copy and enforce the same source and hash checks. If no verified copy remains, stop and request a new release-candidate decision.

## Exact verification

Download [artifact 15539015197](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/46738458953/artifacts/15539015197) from [run 46738458953](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/46738458953). Confirm the run completed successfully, the protected signed-candidate job succeeded, and the run is on `main` at `5f652467f344d8af617f7a28e5f7fcb80f37a279`. Select `MoneyManager-signed-candidate-96`; the similarly named Debug artifact belongs to another package and signer. Extract the three files into a clean directory. Run the following checks with Android build-tools 34.0.0 on the path.

```bash
set -euo pipefail
apk=Money-Manager-1.1.2-build96.apk
sha256sum -c "$apk.sha256"
printf '%s  %s\n' '077b2f7f6b145fa43139d8aae94c7cca9ff36b4d06a292c9bc78060d9c7942e8' "$apk" | sha256sum -c -
badging=$(aapt dump badging "$apk")
grep -F "package: name='com.example.money_manager' versionCode='96' versionName='1.1.2'" <<< "$badging"
grep -Fx "application-label:'Money Manager'" <<< "$badging"
report=$(apksigner verify --verbose --print-certs "$apk")
actual=$(awk -F ': ' '/certificate SHA-256 digest:/ {print tolower($2)}' <<< "$report")
[[ "$actual" == 'be036266d1f5fec18450e0bf3d45ae31bdb87c9ef9581e4b742933718788feea' ]]
```

The independent pinned hash is required in addition to the sidecar check. Verify that code 96 is above the last released compatible code. At audit time that is 63. Also confirm no newer production APK has been distributed through another channel. [Accepted identity](BUILD_96_UPGRADE_UAT_SIGN_OFF.md)

## Publication procedure after approval

1. Complete the final signed regression checklist on these exact bytes and capture the owner's explicit publication approval for this SHA-256. Separately approve the promotion workflow implementation before any production dispatch.
2. Require an explicit default-branch dispatch, the protected `android-release` environment and reviewer approval where supported. Require `ANDROID_RELEASE_PUBLICATION_ENABLED=true` only for the authorized dispatch. Keep the production certificate pin and reject the retired identity. No signing secret, compilation, re-signing or repackaging is needed.
3. Pin repository, successful source run `46738458953`, artifact `15539015197`, source commit, filename, package ID, version/code, signer and APK SHA-256. Recheck the exact APK as above within the approved job. Use Actions read access to retrieve the candidate and grant release write access only to the controlled publication job.
4. Confirm tag `v1.1.2-build96` and release do not exist, or stop to reconcile any existing object. Bind the tag to the **tested source SHA**, including when the default branch has advanced by docs or workflow changes. Create a draft inside the approved job with the unchanged APK, checksum and metadata, and the reviewed [Build 96 release notes](RELEASE_NOTES.md). Re-download the draft asset through an authorized session and confirm the APK hash and signer before publishing. Stop if any identity or gate fails.
5. Publish only after every gate passes. Re-download the public APK and compare its hash with the accepted one. Record release URL, tag target, run and approver. Restore the publication switch to disabled and advance the released compatible version-code floor to 96 after confirmed publication.

## Legacy installation guidance

Published Builds 60 and 63 share the approved signer. Only the Build 63 → 96 device path is verified in this sign-off. Historical retired-signer APKs cannot be replaced in place with Build 96. Keep the installed app and real data intact. Verify a supported external backup and independently restore it on an authorized isolated target, then reconcile balances, opening balances, net worth and record counts before any separately approved migration. Never reuse the retired signing key. [Per-APK compatibility and migration evidence](ANDROID_UPGRADE_COMPATIBILITY_REPORT.md)
