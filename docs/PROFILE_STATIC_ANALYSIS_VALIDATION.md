# Flutter static-analysis validation

The prior local `flutter analyze` attempts failed before source analysis because the Dart CLI tried to create `/home/agent/.dart-tool` on a read-only mount. An additional filesystem permission request did not alter that mount. This hardening run uses Flutter 3.27.4 and `flutter pub get --enforce-lockfile` completed locally. Source compilation is covered by the new Flutter tests. The existing `flutter_ci.yml` workflow runs `flutter analyze --no-pub --fatal-infos` on a writable GitHub Actions runner. Record the branch run ID and outcome here after it completes; no local analyzer PASS is claimed.

The previous branch CI run (`47998969052`, commit `7a9c90b`) reached analysis and failed on an `avoid_renaming_method_parameters` info in `profile_scope.dart:19`. The build parameter was corrected without changing feature activation. A new CI run will provide the final analyzer result.

CI run `48000849659` on `6b3cfdb` found six protected-state access warnings in the new auth adapter and the known scope parameter info. The adapter now reads a public, read-only notifier snapshot; the existing PIN logic is unchanged. Validation on the corrected tip is pending.
