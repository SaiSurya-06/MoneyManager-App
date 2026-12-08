# Gate 1C-B migration-pending UI

`MigrationPendingView` is an internal holding screen containing a no-move explanation and recovery callback. No financial provider or balance is passed to it. A legacy registry identity has `migrationPending` state and cannot obtain a financial database context. This screen is not routed into production because the financial modules remain global; Gate 1C-C must integrate a guarded route and a reviewed recovery flow. No legacy records were copied or activated.
