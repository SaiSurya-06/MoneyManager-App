# Gate 1C-B switch and lifecycle checks

Seven synthetic tests in `test/unit/profile_foundation_test.dart` passed on 8 December 2026. They exercise destination PIN failure, immediate previous-context revocation, rollback of an in-flight transaction after lock, stale biometric completion, fresh-session biometric denial, a pending holding view, and a scoped-context constructor. The internal feature gate is disabled. Device background timing, real PIN plugin lockout, and active Riverpod screen cancellation still require Gate 1C-C integration and device tests.
