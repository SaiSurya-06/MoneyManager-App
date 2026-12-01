# App update architecture

Only the release build with package `com.example.money_manager` can check and install production updates. Settings reads the actual installed version, version code and Android API level. The authenticated app schedules checks without blocking login, and foreground checks respect the default 24-hour interval. Settings offers a manual check, release notes, and an automatic-check preference. Update Now is explicit download consent. Remind Me Later dismisses the offer.

The service reads the fixed GitHub repository's latest published release. It requires `money-manager-update.json` and `money-manager-update.sig`. The installed APK certificate verifies the raw detached metadata signature. Schema 1 binds the repository asset URL, package, version, version code, release date, notes, minimum Android API, artifact size, checksum, signer, classification and source commit. The protected CI job derives those fields from the verified APK and selected default-branch commit.

APK bytes stream to a private cache with bounded size, progress and cancellation. Dart verifies SHA-256, and native Android verifies it again along with file size, package, signed version, minimum SDK and exact signer. The APK remains in private storage until a separate Install Update action. Android's managed unknown-source setting and system installer provide the final consent and signature enforcement. Cancelling installation leaves the existing app and its data usable.

The GitHub distribution service is separate from the platform installation channel. A future Play adapter can replace discovery and installation policy for that channel.
