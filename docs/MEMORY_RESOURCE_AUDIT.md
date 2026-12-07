# Memory and resource audit

Source review found a full in-memory ledger plus future recurrence projection. On large datasets, this is a likely memory pressure source, but no heap profile is available. The new ledger cache retains at most two additional filtered lists and clears them when state changes. No unbounded memoization was introduced.

`AppDatabase` uses one guarded connection. `TransactionsPage` owns and disposes a search debounce and controller. Root notification initialization and post-auth report catch-up are asynchronous. No leak or sustained growth is claimed without a repeated-navigation memory recording. Run a 30-minute physical-device profile session across dashboard, ledger, account, Money Map, report and transaction forms; compare retained heap after forced GCs and check timers/subscriptions.
