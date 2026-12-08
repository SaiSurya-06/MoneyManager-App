# PremiumErrorWidget golden test investigation

Using the repository-pinned Flutter 3.27.4 SDK and the same Linux runner, `test/widget_golden_test.dart` was run on a detached clean worktree at starting commit `7a9c90b`. It failed with **exactly 0.29% and 1,497 differing pixels**, matching the previous Gate 1C-B run. Neither `PremiumErrorWidget` nor its golden was changed in this hardening task. This establishes the mismatch predates these changes on this runner; it does not establish the precise font or rasterizer component responsible. The existing test intentionally skips pixel matching on GitHub Actions due to cross-platform font rendering differences.

No golden file or comparison threshold was changed. The unchanged golden remains a local environment limitation; a future deterministic golden environment should pin fonts and rendering dependencies and then assess an approved image update if appropriate.
