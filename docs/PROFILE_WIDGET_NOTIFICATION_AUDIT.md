# Widget and notification audit

The Android widget provider masks net worth and daily spend whenever `financial_profile_locked` is true, defaulting to locked on a fresh widget store. The internal shell sets that flag and refreshes the widget on entry and lock. Scoped analytics never writes amounts into the widget. The legacy route clears the flag when its own analytics refreshes.

Scoped transaction and budget providers suppress duplicate, category-limit and budget notifications. Scoped automatic PDF generation suppresses the global monthly report alert. Existing daily/weekly scheduled notifications and widget quick actions still belong to the legacy route; the restricted independent-profile shell does not expose them. Physical Android tests must verify widget masking after process restart, profile switching and backgrounding. No claim is made that existing installed legacy widgets were updated before the scoped shell is ever activated.
