# Money Manager Design System 2.0

Phase 2 adds a shared presentation foundation to the existing Flutter theme. Priority screen migration belongs to Phase 3. Use existing providers, route callbacks, and integer minor-unit financial services when applying these components.

## Color tokens

The legacy `AppColors` names remain for existing callers. `MoneyDesignTokens.of(context)` provides the theme-aware values for new components.

| Token | Light | Dark | Use |
|---|---|---|---|
| Background | #FAF9F6 | #101114 | Scaffold |
| Surface | #FFFFFF | #1A1C21 | Standard content |
| Elevated surface | #F2F0EB | #24272E | Emphasis and selection |
| Primary text | #17191F | #F5F5F7 | Figures and headings |
| Secondary text | #626873 | #A5A8B2 | Supporting copy |
| Accent text | #795900 | #FFD98B | Gold text on surfaces |
| Brand amber | #F5B800 | #F5B800 | Filled controls and charts |
| Income | #176747 | #79D6AC | Positive financial status |
| Expense | #A8343E | #FF8A92 | Negative financial status |
| Information | #365C9E | #8BB5FF | Neutral information |
| Billed | #A8343E | #FF8A92 | Credit liability segment |
| Unbilled | #F5B800 | #F5B800 | Credit liability segment |
| Available credit | #E3E1DB | #555963 | Credit availability segment |
| Decorative border | #E3E1DB | #32353D | Nonessential dividers |
| Control border | #646A74 | #8D919B | Interactive boundaries |
| Focus border | #795900 | #FFD98B | Focus and selected state |

The accent text ratios are 6.48:1 on white and 12.62:1 on dark surface. Primary text on amber is 9.82:1. Secondary text ratios are 5.32:1 in light and 7.18:1 in dark. Control borders exceed 5:1 on the adjacent background. Decorative borders are only for nonessential separation. Pair semantic color with words, signs, icons, or labels.

## Typography and locale

DM Sans supplies body and label text. Manrope supplies larger headings and tabular financial figures. Both are locally bundled under SIL OFL. Manrope includes the rupee glyph and a `tnum` OpenType feature. DM Sans includes the rupee glyph but has no `tnum`, so financial amount styles use Manrope. Neither variable font covers Devanagari. A locally bundled Noto Sans Devanagari fallback covers Hindi. Verify Spanish and Hindi on physical Android before release. The three variable font assets total about 1.0 MB before Flutter font subsetting.

Avoid truncating amounts. `MoneyAmount` accepts an already formatted string and wraps when space is limited. It never rounds or recalculates values.

## Spacing, shape, elevation, layout

`MoneySpacing` has 4, 8, 12, 16, 24, and 32 dp steps, plus a 48 dp minimum target. `MoneyShape` uses 12 dp controls, 20 dp cards, and 26 dp heroes. `MoneyElevation` supplies none, raised, and overlay levels. `MoneyLayout` selects one column below 360 dp, two below 600 dp, and three above, with a 720 dp content cap. Screen use of these breakpoints requires actual layout testing at 200% text.

`MoneyIcons` names the existing route destinations and privacy states. It maps to Material outlined icons and does not alter routes.

## Shared component inventory

| Component | Purpose | Input source |
|---|---|---|
| MoneyAmount | Fully readable, tabular financial value | Formatted value from existing service |
| MoneyCard, MoneyMetric, MoneyHero | Surface, metric, hero layouts | Existing presentation providers |
| MoneySectionHeader, MoneyStatePanel, MoneyLoadingState | Section and state hierarchy | Existing loading/error state |
| MoneyAccountSummary, MoneyBillingSummary | Account and card presentations | Existing account and billing providers |
| MoneyUtilizationBar | Three semantic credit segments | Existing billed, unbilled, available fractions |
| MoneyChartFrame, MoneyChartLegend, MoneyChartPalette | Chart framing and theme colors | Existing chart datasets |
| MoneyFilterChip, MoneyPeriodSelector | Filtering and period controls | Existing callbacks |
| MoneySearchField, MoneyComposer | Text input | Existing controllers and callbacks |
| MoneyChatBubble | Existing user and assistant messages | Existing Chat state |
| MoneyCalendarCell, MoneyCalendarPicker | Date selection with list fallback when seven 48 dp cells do not fit | Existing calendar callbacks and month layout |
| MoneyIconAction | Labeled 48 dp icon control | Existing callback |
| MoneyConfirmation | Explicit confirm/cancel | Existing business action |
| MoneyStateTransition | Interruptible local state fade | Existing keyed state |

The components perform presentation only. `MoneyUtilizationBar` guards against nonfinite display fractions and exposes a caller-provided semantic label. Financial reconciliation remains in existing services and providers.

## Motion and reduced motion

`MoneyMotion` defines 90 ms press, 150 ms navigation, 180 ms message, 200 ms month, 220 ms card, 250 ms sheet, and 300 ms chart durations. `MoneyMotion.effective(context, duration)` resolves to zero when Android's reduced-motion signal reaches `MediaQuery.disableAnimations`. `MoneyStateTransition` applies it to dynamically replaced content. Use stable keys so unrelated provider rebuilds do not replay an animation. No animation may delay data operations or change a displayed financial value.

Existing screen-specific animations have not been converted in Phase 2. Reduced-motion coverage for those animations is part of the later screen migration and Android acceptance testing.

## Functional boundary

Build 117 schema 19, auth, route ownership, billing, Money Map, archived accounts, Partner Sharing, backup/restore, reports, and AI service remain authoritative. Active net worth is the signed minor-unit sum of active non-credit-card accounts. The design components do not read or alter those values.
