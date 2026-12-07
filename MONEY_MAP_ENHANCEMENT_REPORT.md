# Money Map enhancements

## BUG-002

Pinned Intl formatted 1,300 as `₹1.3T` using the calendar's previous `en_IN` compact currency setup. The replacement produces `₹1.3K` from exact paise. Compact INR uses half-up rounding, up to one decimal place, and K, L and Cr suffixes. The lakh cutoff is ₹99,950 and the crore cutoff is ₹99,99,500. The specified crore cutoff takes priority over ordinary lakh rounding near 100L, so the interval immediately below it is shown as ₹99.9L. Values whose whole-rupee magnitude rounds to zero display as ₹0. A rounded magnitude of ₹1,000 promotes to ₹1K. Non-INR calendar amounts use their existing Intl behavior and the ledger’s fixed hundredths scale. Yen and dinar regression cases cover currencies with display precision other than two digits. Full INR labels preserve paise, including the minimum signed SQLite integer. Production compact call sites were searched with `rg -n 'NumberFormat.compact' lib`.

Verified four formatter tests and two calendar widget tests in `compact_currency_test.dart` and `calendar_compact_test.dart`. The normal 320 px view uses compact cells and exposes the full amount through semantics and day details. The existing agenda takes over at 200% text and exposes the full amount in its visible and accessible labels.

## MM-001

The projection consumes the existing engine's daily allocation schedule and starts with today's remaining minor units. It adds future allowances through the last day of the same month, assumes no additional spending and ignores future-dated spending for the estimate. Zero is treated as exhausted allowance. For a ₹1,300 deficit at ₹500 per day, recovery is day 3 at ₹200. A ₹1,000 deficit reaches zero on day 2 and becomes spendable on day 3 at ₹500. Today's local date is injectable for the pure calculation and the overview. The same monthly summary updates when transactions or budget inputs change.

The dashboard shows the date, positive amount and assumption when recovery is possible, or the required month-end message when it is not. A missing budget suppresses the estimate. The information icon uses the existing accessible financial explanation control.

Five projection tests cover fixed and variable allowance, exact zero, month end, leap year, midnight, zero future allocation, excluded spending, refunds and edited inputs. Widget tests cover recovery text and explanation, the existing Budget Guide, and the overview in light and dark themes at 200% text. The verified recovery test command passed all 11 selected tests.
