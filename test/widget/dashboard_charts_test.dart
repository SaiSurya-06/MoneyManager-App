import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/pages/dashboard/widgets/chart_section.dart';
import 'package:money_manager/pages/dashboard/widgets/summary_cards.dart';
import 'package:money_manager/providers/analytics_provider.dart';
import 'package:money_manager/providers/auth_provider.dart';

import 'ledger_widget_support.dart';

/// The Dashboard charts on invented figures, on a small phone.
void main() {
  CategorySpending share(String name, double amount, double percentage) =>
      CategorySpending(categoryName: name, amount: amount, percentage: percentage, colorHex: 'E53935');

  Future<void> pump(WidgetTester tester, {double above = 0, List<CategorySpending>? categories}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [authProvider.overrideWith((ref) => TestAuth())],
      child: MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                SizedBox(height: above),
                ChartSection(
                  monthlyData: [
                    MonthlyComparison(month: 'Nov', income: 20000, expense: 10000),
                    MonthlyComparison(month: 'Dec', income: 20000, expense: 15000),
                  ],
                  categoryData: categories ?? [share('Food', 750, 75), share('Rent', 250, 25)],
                  incomeCategoryData: const [],
                  personCategoryData: const [],
                  personIncomeCategoryData: const [],
                  netWorthData: [
                    NetWorthPoint(date: DateTime(2026, 12, 14), amount: 1000),
                    NetWorthPoint(date: DateTime(2026, 12, 15), amount: 3000),
                    NetWorthPoint(date: DateTime(2026, 12, 16), amount: 2000),
                  ],
                  isLoading: false,
                ),
                const SizedBox(height: 1000),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  int spots(WidgetTester tester) => tester.widget<LineChart>(find.byType(LineChart)).data.lineBarsData.single.spots.length;

  testWidgets('the line is drawn once the chart is scrolled into view', (tester) async {
    await pump(tester, above: 1200);
    expect(spots(tester), 1);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(spots(tester), 3);
    expect(find.textContaining('100.0%'), findsOneWidget, reason: '1000 to 2000');
  });

  testWidgets('an exact net worth stays covered until the PIN check', (tester) async {
    await pump(tester);
    expect(find.text('••••••'), findsNWidgets(3));
    expect(find.textContaining('2,000.00'), findsNothing);
    ProviderScope.containerOf(tester.element(find.byType(ChartSection))).read(netWorthVisibleProvider.notifier).state =
        true;
    await tester.pumpAndSettle();
    expect(find.text('••••••'), findsNothing);
    expect(find.textContaining('2,000.00'), findsOneWidget);
  });

  testWidgets('Monthly opens on the running month and shows what was saved', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(find.text('Saved in Dec'), findsOneWidget);
    expect(find.text('25% of income'), findsOneWidget);
    expect(find.text('50% more than Nov'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a category picked in the list is read out in the ring', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();
    expect(find.text('Total'), findsOneWidget);
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(find.text('Food'), findsNWidgets(2));
    expect(find.text('75.0%'), findsOneWidget);
    expect(find.text('Total'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the smallest of many categories share a slice until all are asked for', (tester) async {
    await pump(tester, categories: [for (var i = 0; i < 10; i++) share('Cat $i', 100, 10)]);
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();
    expect(find.text('3 others'), findsOneWidget);
    expect(find.text('Cat 9'), findsNothing);
    await tester.ensureVisible(find.text('Show all 10'));
    await tester.tap(find.text('Show all 10'));
    await tester.pumpAndSettle();
    expect(find.text('Cat 9'), findsOneWidget);
  });
}
