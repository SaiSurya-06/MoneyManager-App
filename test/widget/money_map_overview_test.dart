import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/analytics/daily_budget_calculator.dart';
import 'package:money_manager/core/theme/app_theme.dart';
import 'package:money_manager/models/transaction.dart';
import 'package:money_manager/pages/budgets/widgets/financial_info.dart';
import 'package:money_manager/pages/budgets/widgets/money_map_overview.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('overview fits 320 px at 200% text in dark=$dark',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> show(int budget, int spent) async {
        await tester.pumpWidget(MaterialApp(
          theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: MoneyMapOverview(
                currency: 'INR',
                incomeMinor: 5000000,
                allocatedMinor: 3000000,
                currentMonth: true,
                futureMonth: false,
                summary: DailyBudgetMonthSummary(
                  totalBudgetMinor: budget,
                  totalSpentMinor: spent,
                  netRolloverBalanceMinor: -100,
                  totalDays: 1,
                  currentDay: 1,
                  days: [
                    DailyBudgetDay(
                      date: DateTime(2026, 12, 1),
                      dayNumber: 1,
                      baseAllowanceMinor: budget,
                      carriedInMinor: -100,
                      availableMinor: budget - 100,
                      actualSpentMinor: spent,
                      carriedOutMinor: budget - spent - 100,
                      status: 'over',
                      transactions: const [],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await show(100000, 125075);
      expect(find.text('Today’s allowance exceeded'), findsOneWidget);
      expect(find.text('Budget exceeded'), findsOneWidget);
      expect(find.text('₹250.75'), findsOneWidget);
      expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byType(LinearProgressIndicator),
              )
              .value,
          1);

      await show(0, 0);
      expect(find.text('No spending budget'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });
  }
  testWidgets('overview explains recovery and updates when the deficit changes',
      (tester) async {
    final today = DateTime(2026, 4, 1);
    Future<void> show(DateTime date, double spent) async {
      final summary = DailySpendingCalculator.calculate(
        year: date.year,
        month: date.month,
        monthlyBudgetMinor: 1500000,
        referenceDate: date,
        transactions: [
          Transaction(
              accountId: 1,
              categoryId: 1,
              title: 'Expense',
              amount: spent,
              type: 'expense',
              date: date,
              isPrivate: false,
              createdAt: date),
        ],
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
          child: MoneyMapOverview(
              summary: summary,
              currency: 'INR',
              incomeMinor: 2000000,
              allocatedMinor: 1500000,
              currentMonth: true,
              futureMonth: false,
              referenceDate: date),
        )),
      ));
      await tester.pumpAndSettle();
    }

    await show(today, 1800);
    expect(find.text('Budget recovery in 3 days'), findsOneWidget);
    expect(find.text('Available on Apr 4, 2026 – ₹200.00'), findsOneWidget);
    await tester.tap(find.byTooltip('About budget recovery'));
    await tester.pumpAndSettle();
    expect(find.text(FinancialMetric.recovery.description), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await show(today, 300);
    expect(find.byTooltip('About budget recovery'), findsNothing);
    await show(DateTime(2026, 4, 30), 15001);
    expect(
        find.text(
            'Budget will not recover within this month at the current allocation.'),
        findsOneWidget);
    expect(find.textContaining('Available on'), findsNothing);
  });
}
