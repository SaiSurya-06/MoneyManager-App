# Background job isolation

Recurring posting uses the scoped `TransactionDao` and its authorized transaction lease when invoked inside a financial scope. Database uniqueness on recurrence occurrence and the manager transaction boundary remain in place. Analytics refresh uses scoped providers; disposed provider timers are cancelled. Partner polling is scoped to the notifier and revocation checks are made before publishing results. Scoped monthly PDF generation suppresses global notification side effects.

Legacy automatic backup, Google Drive, global scheduled reminders, widgets and unscoped background jobs are not enabled in the restricted internal shell. No background UUID scheduler or cloud backup job is activated. Exactly-once recurrence behavior needs an end-to-end Android restart test before full-route activation.
