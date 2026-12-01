# Money Map UX redesign

Track shows the current month's safe-to-spend estimate and a single monthly summary for planned spending, eligible spending and remaining or overspent money. The month controls update the same selection as the other Money Map workflows. The redesigned calendar uses compact spending amounts, distinguishes daily statuses, emphasizes today's cell and gives screen readers the full date, status and amount. The list layout is used at larger text scales. Day details show the allowance, previous rollover, spent amount, remaining amount, carry-forward and associated transactions.

Plan, Track, Review and Adjust remain available. The daily calculator and eligibility rules are shared with existing budget logic. INR values in the monthly summary use Indian grouping.

The screenshots show the actual Track widget rendered using a seeded database in Flutter's Linux widget runner at a 390 × 844 logical viewport. The same INR fixture and host fonts were used on `032b424` and the candidate. The baseline reproduced an 8.4-pixel overflow. The candidate capture completed without an overflow. These captures cover the default dark theme at that size. A light-theme, dynamic text and TalkBack sweep on Android remains pending.

- [Before](docs/money-map/track-before.png)
- [After](docs/money-map/track-after.png)
