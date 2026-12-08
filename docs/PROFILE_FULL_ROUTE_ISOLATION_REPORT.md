# Full-route isolation review

The ordinary production router remains legacy-only because `independentFinancialProfilesEnabled` is false. The internal shell exposes a small scoped financial summary and profile authentication only. It has no path to settings, legacy backup, Partner Sharing, PDF, widgets or notifications.

Converted financial paths include account, transaction, category, budget, debt/loan, savings, weekly-check-in, planning, template, analytics, Money Map, intelligence and diagnostic DAOs/providers; monthly report page/service; and CSV/JSON export paths. Every scoped SQL operation uses the captured authorized UUID session and fails after revocation.

Remaining `AppDatabase.instance` callers are legacy constructor defaults, `user_profile_dao`, legacy backup/restore, settings database close, schema creation, balance recalculation on an already supplied executor, and static utility parsing. The legacy PDF path remains as an explicit default. Excel export is blocked in scoped mode. The normal router and nested full financial routes have not undergone physical profile-switch navigation UAT. No full-route activation is approved.
