import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/analytics/daily_budget_calculator.dart';
import 'package:money_manager/models/transaction.dart';
import 'package:money_manager/pages/budgets/widgets/daily_spending_calendar.dart';
import 'package:money_manager/providers/accounts_provider.dart';
import 'package:money_manager/providers/auth_provider.dart';
import 'package:money_manager/providers/budgets_provider.dart';
import 'package:money_manager/providers/categories_provider.dart';
import 'package:money_manager/providers/monthly_budget_summary_provider.dart';

class _Auth extends AuthNotifier {
  @override
  Future<void> checkProfile() async {}
}

class _Accounts extends AccountsNotifier {
  @override
  Future<void> loadAccounts() async {}
}

class _Categories extends CategoriesNotifier {
  _Categories(super.ref);

  @override
  Future<void> loadCategories() async {}
}

class _Budgets extends BudgetsNotifier {
  _Budgets(super.ref);

  @override
  Future<void> loadBudgetsForMonth(String month) async {
    state = BudgetsState(
        budgets: [], categorySpendings: {}, selectedMonth: '2026-04');
  }
}

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('320px calendar exposes full amount at text scale $scale',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final day = DateTime(2026, 4, 1);
      final summary = DailySpendingCalculator.calculate(
        year: day.year,
        month: day.month,
        monthlyBudgetMinor: 1500000,
        referenceDate: day,
        transactions: [
          Transaction(
              accountId: 1,
              categoryId: 1,
              title: 'Test spend',
              amount: 1300,
              type: 'expense',
              date: day,
              isPrivate: false,
              createdAt: day),
        ],
      );
      await tester.pumpWidget(ProviderScope(
        overrides: [
          authProvider.overrideWith((_) => _Auth()),
          accountsProvider.overrideWith((_) => _Accounts()),
          categoriesProvider.overrideWith(_Categories.new),
          budgetsProvider.overrideWith(_Budgets.new),
          monthlyBudgetSummaryProvider.overrideWith((ref, _) => summary),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: DailySpendingCalendar(),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      if (scale == 1) {
        expect(find.text('₹1.3K'), findsOneWidget);
      } else {
        expect(find.text('₹1,300.00 spent · Over allowance'), findsOneWidget);
      }
      final fullAmount = find.bySemanticsLabel(RegExp(r'₹1,300\.00 spent'));
      expect(fullAmount, findsOneWidget);
      await tester.ensureVisible(fullAmount);
      await tester.tap(fullAmount);
      await tester.pumpAndSettle();
      expect(find.text('₹1,300.00'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}
