# Riverpod optimization

`TransactionsNotifier` holds all ledger rows and filter state. Previously every ledger widget rebuild filtered and sorted the full history. It now caches saved and projected filtered lists for the exact current state object. Any transaction reload or filter update replaces state and clears both variants. The cache is bounded to two lists; it does not cache balances or hide financial updates. Filter account IDs and selected tags become sets for each recomputation, and the search term is lowercased once.

The root app still watches auth state because status, profile and theme affect routing. Broad dashboard/analytics watchers were identified but not changed without rebuild traces. Provider rebuild counts before/after are **NOT MEASURED**; use Riverpod diagnostics in a profile session. `test/unit/transfer_ledger_test.dart` checks cache reuse and invalidation.
