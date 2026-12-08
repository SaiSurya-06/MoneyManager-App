# Flutter static-analysis validation

Flutter 3.27.4 and `flutter pub get --enforce-lockfile` completed locally. Local `flutter analyze` was blocked before source analysis because the Dart CLI could not create `/home/agent/.dart-tool` on the read-only sandbox mount; an additional filesystem permission request did not change the mount.

The GitHub Actions `flutter_ci.yml` runner provides a writable cache. Earlier branch runs identified and resolved an overridden `build` parameter lint and protected notifier state reads. On final code commit `49e2e20`, [run 48002431691](https://github.com/SaiSurya-06/MoneyManager-App/actions/runs/48002431691) completed successfully: `flutter pub get --enforce-lockfile`, `flutter analyze --no-pub --fatal-infos`, `flutter test --no-pub`, the Node sync test, and debug APK metadata verification all passed. Signed APK jobs were skipped. The full local suite also passed 210/210 under the workflow's rendering conditions. No local analyzer PASS is claimed.
