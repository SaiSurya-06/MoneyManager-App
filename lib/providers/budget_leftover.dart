import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/analytics/daily_budget_calculator.dart';
import '../core/database/daos/budget_dao.dart';
import '../core/database/daos/transaction_dao.dart';
import '../core/database/database.dart';
import '../core/notifications/notification_service.dart';
import '../core/utils/app_logger.dart';
import '../core/utils/date_helpers.dart';
import '../core/utils/money.dart';
import '../models/account.dart';
import 'monthly_budget_summary_provider.dart';

/// The month-end question about budget money that was not spent.
class BudgetLeftover {
  BudgetLeftover._();

  /// The question opens at this hour on the last day of the month, when the notification is shown.
  static const _hour = 19;

  /// Days of the next month in which a missed question is still asked.
  static const _graceDays = 7;

  static const _storage = FlutterSecureStorage();
  static const _key = 'budget_leftover_asked';

  static DateTime _opensAt(DateTime now) => DateTime(now.year, now.month + 1, 0, _hour);

  /// The month ('YYYY-MM') to ask about at [now], or null outside the days around a month's end.
  static String? monthToAsk(DateTime now) {
    if (now.day <= _graceDays) return DateHelpers.toMonthString(DateTime(now.year, now.month - 1));
    return now.isBefore(_opensAt(now)) ? null : DateHelpers.toMonthString(now);
  }

  /// What [month]'s Needs and Wants budget has left: the Money Map's "Remaining monthly budget",
  /// whichever month it shows. Zero or less when nothing is left or there is no budget.
  static Future<int> minorFor(String month) async {
    final db = await AppDatabase.instance.database;
    final plans = await db.query('planning_meta', where: 'month = ?', whereArgs: [month]);
    final budgets = await BudgetDao().getBudgetsForMonth(month);
    final transactions = await TransactionDao().getTransactionsForMonth(month);
    final plan = plans.firstOrNull;
    final stored = plan?['estimated_income_minor'] as int? ?? 0;
    final date = DateHelpers.parseMonthString(month);
    return DailySpendingCalculator.calculate(
      year: date.year,
      month: date.month,
      monthlyBudgetMinor: moneyMapLimitMinor(
        budgets,
        planIncomeMinor: plan == null || stored != 0
            ? stored
            : Money.fromMajorUnits((plan['estimated_income'] as num).toDouble()).minorUnits,
        needsPct: (plan?['needs_pct'] as num?)?.toDouble() ?? 0,
        wantsPct: (plan?['wants_pct'] as num?)?.toDouble() ?? 0,
        planCompleted: plan?['is_completed'] == 1,
      ),
      transactions: moneyMapSpending(budgets, transactions),
    ).remainingMinor;
  }

  static String _day(DateTime now) => now.toIso8601String().substring(0, 10);

  /// The month and amount to ask about now, or null. An unanswered question returns the next day.
  static Future<({String month, int minor})?> due(DateTime now) async {
    final month = monthToAsk(now);
    if (month == null) return null;
    final asked = await _storage.read(key: _key);
    if (asked == '$month done' || asked == '$month ${_day(now)}') return null;
    final minor = await minorFor(month);
    return minor > 0 ? (month: month, minor: minor) : null;
  }

  static Future<void> markAsked(String month, DateTime now) =>
      _storage.write(key: _key, value: '$month ${_day(now)}');

  static Future<void> markAnswered(String month) => _storage.write(key: _key, value: '$month done');

  /// Sets this month's notification to the amount left now. A scheduled text cannot change by
  /// itself, so this runs each time the app is left.
  static Future<void> schedule(DateTime now) async {
    try {
      final at = _opensAt(now);
      if (!at.isAfter(now)) return;
      await NotificationService.instance
          .scheduleBudgetLeftover(await minorFor(DateHelpers.toMonthString(now)), at);
    } catch (e) {
      AppLogger.w('Could not set the budget leftover reminder', error: e, tag: 'BudgetLeftover');
    }
  }

  /// Accounts that can receive the money, likeliest first: an emergency fund by its name, then
  /// Savings, then Investment, then the rest. Never a card.
  static List<Account> destinations(List<Account> active) {
    final result = [for (final a in active) if (a.type != 'Credit Card') a];
    // By rank, then in the user's own order: List.sort does not keep equal items in place.
    return [for (var rank = 0; rank < 4; rank++) ...result.where((a) => _rank(a) == rank)];
  }

  static int _rank(Account a) => a.name.toLowerCase().contains('emergency')
      ? 0
      : switch (a.type) { 'Savings' => 1, 'Investment' => 2, _ => 3 };

  /// The everyday account with the most money; one kept for saving only when there is no other.
  static Account? suggestedSource(List<Account> active) {
    final own = destinations(active);
    final everyday = own.where((a) => _rank(a) == 3);
    return (everyday.isEmpty ? own : everyday)
        .fold<Account?>(null, (best, a) => best == null || a.balanceMinorUnits > best.balanceMinorUnits ? a : best);
  }
}
