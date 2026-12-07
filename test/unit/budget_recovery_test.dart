import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/analytics/daily_budget_calculator.dart';
import 'package:money_manager/models/transaction.dart';

Transaction spend(DateTime date, double amount, {bool included = true}) =>
    Transaction(
        accountId: 1,
        categoryId: 1,
        title: 'Spend',
        amount: amount,
        type: 'expense',
        date: date,
        isPrivate: false,
        createdAt: date,
        isBudgetIncluded: included);

DailyBudgetMonthSummary summary(
        DateTime date, int budget, List<Transaction> entries) =>
    DailySpendingCalculator.calculate(
        year: date.year,
        month: date.month,
        monthlyBudgetMinor: budget,
        transactions: entries,
        referenceDate: date);

void main() {
  test('fixed allocation recovers to the first positive balance', () {
    final today = DateTime(2026, 4, 1, 23, 59);
    for (final (spent, expectedMinor) in [(1800.0, 20000), (1500.0, 50000)]) {
      final entries = [spend(today, spent)];
      final current = summary(today, 1500000, entries);
      final projected = DailySpendingCalculator.projectRecovery(current,
          referenceDate: today);
      expect(projected.recoverableThisMonth, isTrue);
      expect(projected.days, 3);
      expect(projected.date, DateTime(2026, 4, 4));
      expect(projected.balanceMinor, expectedMinor);
      expect(current.today!.remainingMinor, 50000 - (spent * 100).round());
      for (var day = 2; day <= 4; day++) {
        final actual = summary(DateTime(2026, 4, day), 1500000, entries);
        expect(
            actual.today!.remainingMinor, 50000 * day - (spent * 100).round());
      }
    }
  });

  test('variable paise allocation and leap-year recovery match daily engine',
      () {
    final today = DateTime(2028, 2, 1);
    final entries = [spend(today, 0.04)];
    final current = summary(today, 32, entries);
    expect(current.days.take(4).map((day) => day.baseAllowanceMinor),
        [2, 2, 2, 1]);
    final result =
        DailySpendingCalculator.projectRecovery(current, referenceDate: today);
    expect(result.days, 2);
    expect(result.date, DateTime(2028, 2, 3));
    expect(result.balanceMinor, 2);
    expect(summary(DateTime(2028, 2, 2), 32, entries).today!.remainingMinor, 0);
    expect(summary(result.date!, 32, entries).today!.remainingMinor,
        result.balanceMinor);

    final lastTwoDays = DateTime(2028, 2, 28);
    final lateEntries = [spend(lastTwoDays, 14200)];
    final lateMonth = summary(lastTwoDays, 1450000, lateEntries);
    final leap = DailySpendingCalculator.projectRecovery(lateMonth,
        referenceDate: lastTwoDays);
    expect(leap.date, DateTime(2028, 2, 29));
    expect(leap.balanceMinor, 30000);
  });

  test('zero and positive balances, disabled budget, midnight and month end',
      () {
    final first = DateTime(2026, 4, 1);
    BudgetRecoveryProjection project(int budget, double spent) {
      final current = summary(first, budget, [spend(first, spent)]);
      return DailySpendingCalculator.projectRecovery(current,
          referenceDate: first);
    }

    expect(project(1500000, 500).reason, BudgetRecoveryReason.noDeficit);
    expect(project(1500000, 25).reason, BudgetRecoveryReason.noDeficit);
    expect(project(0, 25).reason, BudgetRecoveryReason.noBudget);

    final late = DateTime(2026, 4, 30, 23, 59, 59);
    final entries = [spend(late, 15001)];
    final month = summary(late, 1500000, entries);
    final result =
        DailySpendingCalculator.projectRecovery(month, referenceDate: late);
    expect(result.reason, BudgetRecoveryReason.monthEnd);
    expect(result.date, isNull);
    expect(result.days, isNull);
    expect(month.today!.carriedOutMinor, 0);
    final next = DateTime(2026, 5);
    expect(
        DailySpendingCalculator.projectRecovery(month, referenceDate: next)
            .reason,
        BudgetRecoveryReason.outsideMonth);
    expect(summary(next, 1550000, entries).today!.remainingMinor, 50000);
  });

  test('zero future allowances cannot recover an existing deficit', () {
    final first = DateTime(2026, 4, 1);
    final month = summary(first, 1, [spend(first, 0.02)]);
    expect(month.days[1].baseAllowanceMinor, 0);
    final result =
        DailySpendingCalculator.projectRecovery(month, referenceDate: first);
    expect(result.reason, BudgetRecoveryReason.monthEnd);
    expect(result.days, isNull);
  });

  test(
      'edits, refunds, exclusions and budget changes update projections without writes',
      () {
    final first = DateTime(2026, 4, 1);
    final original = spend(first, 1800);
    final excluded = spend(first, 10000, included: false);
    BudgetRecoveryProjection project(List<Transaction> entries,
            {int budget = 1500000}) =>
        DailySpendingCalculator.projectRecovery(summary(first, budget, entries),
            referenceDate: first);
    expect(project([original, excluded]).days, 3);
    expect(project([original.copyWith(amount: 1000)]).days, 2);
    expect(project([original, spend(first, -900)]).days, 1);
    expect(project([excluded]).reason, BudgetRecoveryReason.noDeficit);
    expect(project([original], budget: 3000000).days, 1);
    expect(original.amountMinorUnits, 180000);
  });
}
