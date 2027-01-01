import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/analytics/daily_budget_calculator.dart';
import 'package:money_manager/models/transaction.dart';
import 'package:money_manager/pages/analytics/widgets/overview_tab.dart';
import 'package:money_manager/theme/app_theme.dart';

/// MAP-2: Safe to Spend Today never offers more than the month has left once
/// spending recorded for later this month is counted. INR, figures in paise.
void main() {
  Transaction expense(DateTime date, double amount) => Transaction(
      accountId: 1, categoryId: 10, title: 'UAT_Rent', type: 'expense',
      amount: amount, date: date, createdAt: date,
      isBudgetIncluded: true, isPrivate: false);

  test('rent entered for the 28th caps today at what the month has left', () {
    final summary = DailySpendingCalculator.calculate(
      year: 2026, month: 11, monthlyBudgetMinor: 3000000,
      transactions: [expense(DateTime(2026, 11, 28), 25000)],
      referenceDate: DateTime(2026, 11, 15),
    );
    expect(summary.today!.remainingMinor, 1500000);
    expect(summary.remainingMinor, 500000);
    expect(summary.safeTodayMinor, 500000);
  });

  test('without later-dated spending it is today\'s allowance left', () {
    final summary = DailySpendingCalculator.calculate(
      year: 2026, month: 11, monthlyBudgetMinor: 3000000,
      transactions: [expense(DateTime(2026, 11, 3), 7300)],
      referenceDate: DateTime(2026, 11, 15),
    );
    expect(summary.safeTodayMinor, 770000);
    expect(summary.remainingMinor, 2270000);
  });

  test('a month that has not started has no figure for today', () {
    final summary = DailySpendingCalculator.calculate(
      year: 2026, month: 12, monthlyBudgetMinor: 3000000,
      transactions: const [], referenceDate: DateTime(2026, 11, 15),
    );
    expect(summary.safeTodayMinor, isNull);
  });

  group('bills paid from Essentials budgets do not use the daily allowance', () {
    const rent = 1, home = 2, food = 3;
    Transaction spend(int category, double amount, int day, {int? id, int? parentId}) => Transaction(
        id: id, parentId: parentId, accountId: 1, categoryId: category, title: 'UAT', type: 'expense',
        amount: amount, date: DateTime(2027, 1, day), createdAt: DateTime(2027, 1, day),
        isBudgetIncluded: true, isPrivate: false);
    DailyBudgetMonthSummary on(int day, List<Transaction> transactions,
            {int limit = 3850000, Map<int, int> essentials = const {rent: 1250000, home: 600000}}) =>
        DailySpendingCalculator.calculate(
          year: 2027, month: 1, monthlyBudgetMinor: limit, transactions: transactions,
          essentials: essentials, referenceDate: DateTime(2027, 1, day),
        );

    test('rent and home paid on the 1st leave the day within its allowance', () {
      final summary = on(1, [spend(food, 500, 1), spend(home, 6000, 1), spend(rent, 12500, 1)]);
      expect(summary.today!.baseAllowanceMinor, 64517, reason: '20,000 over 31 days');
      expect(summary.safeTodayMinor, 14517);
      expect(summary.today!.status, 'under');
      expect(summary.totalSpentMinor, 1900000, reason: 'the month still counts every bill');
      expect(summary.remainingMinor, 1950000);
      expect((summary.everydayBudgetMinor, summary.everydaySpentMinor, summary.everydayLeftMinor), (2000000, 50000, 1950000));
    });

    test('only the part above an Essentials budget counts', () {
      expect(on(1, [spend(rent, 12600, 1)]).safeTodayMinor, 64517 - 10000);
      expect(on(2, [spend(rent, 12500, 1), spend(rent, 100, 2)]).safeTodayMinor, 2 * 64517 - 10000);
    });

    test('a bill not paid yet, or dated later, stays kept aside', () {
      final unpaid = on(31, const []);
      expect(unpaid.safeTodayMinor, 2000000);
      expect(unpaid.remainingMinor, 3850000);
      expect(on(1, [spend(rent, 12500, 28)]).safeTodayMinor, 64517);
    });

    test('a split bill is matched by its parts', () {
      final summary = on(1, [
        spend(food, 12600, 1, id: 1),
        spend(rent, 12500, 1, id: 2, parentId: 1),
        spend(food, 100, 1, id: 3, parentId: 1),
      ]);
      expect(summary.safeTodayMinor, 64517 - 10000);
    });

    test('with only Essentials budgeted the whole budget is spread, as before', () {
      final summary = on(1, [spend(rent, 100, 1)], limit: 1850000);
      expect(summary.safeTodayMinor, 1850000 ~/ 31 + 1 - 10000);
    });
  });

  test('Trend Analytics words Safe to Spend Today as the Money Map does, and zero is not green', () {
    expect(safeTodayNote(0, hasLimit: false, capped: false), (subtitle: 'Set a budget or plan to see this', color: null));
    expect(safeTodayNote(0, hasLimit: true, capped: false), (subtitle: 'Nothing left to spend today', color: null));
    expect(safeTodayNote(354.84, hasLimit: true, capped: true), (subtitle: 'Keep budget compliance', color: Colors.green));
    expect(safeTodayNote(-1000, hasLimit: true, capped: false),
        (subtitle: 'Nothing left to spend today', color: AppColors.expense));
    expect(safeTodayNote(-1000, hasLimit: true, capped: true),
        (subtitle: 'Spending recorded for later this month uses the rest of this month’s budget', color: AppColors.expense));
  });
}
