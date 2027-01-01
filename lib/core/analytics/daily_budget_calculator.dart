import '../../models/budget.dart';
import '../../models/transaction.dart';
import '../finance/ledger_rules.dart';

/// Represents a single day in the Money Map Daily Spending Calendar.
class DailyBudgetDay {
  final DateTime date;
  final int dayNumber;
  final int baseAllowanceMinor;
  final int carriedInMinor;
  final int availableMinor;
  final int actualSpentMinor;

  /// The part of [actualSpentMinor] paid from an Essentials budget, which the daily allowance leaves out.
  final int essentialsSpentMinor;
  final int carriedOutMinor;
  final String status; // 'under', 'at', 'over', 'future'
  final List<Transaction> transactions;

  const DailyBudgetDay({
    required this.date,
    required this.dayNumber,
    required this.baseAllowanceMinor,
    required this.carriedInMinor,
    required this.availableMinor,
    required this.actualSpentMinor,
    this.essentialsSpentMinor = 0,
    required this.carriedOutMinor,
    required this.status,
    required this.transactions,
  });

  double get baseAllowance => baseAllowanceMinor / 100.0;
  double get carriedIn => carriedInMinor / 100.0;
  double get available => availableMinor / 100.0;
  double get actualSpent => actualSpentMinor / 100.0;
  double get essentialsSpent => essentialsSpentMinor / 100.0;
  double get carriedOut => carriedOutMinor / 100.0;

  int get remainingMinor => availableMinor - (actualSpentMinor - essentialsSpentMinor);

  bool get isUnderBudget => status == 'under';
  bool get isOverBudget => status == 'over';
  bool get isAtBudget => status == 'at';
  bool get isFuture => status == 'future';
}

/// Represents the monthly overview summary for daily spending and rollover.
class DailyBudgetMonthSummary {
  final int totalBudgetMinor;
  final int totalSpentMinor;
  final int netRolloverBalanceMinor;

  /// The Essentials budgets kept out of the daily allowance; zero when nothing is kept aside.
  final int essentialsBudgetMinor;

  /// What the Essentials budgets still hold for bills not paid yet.
  final int essentialsLeftMinor;
  final int totalDays;
  final int currentDay;
  final List<DailyBudgetDay> days;

  const DailyBudgetMonthSummary({
    required this.totalBudgetMinor,
    required this.totalSpentMinor,
    required this.netRolloverBalanceMinor,
    this.essentialsBudgetMinor = 0,
    this.essentialsLeftMinor = 0,
    required this.totalDays,
    required this.currentDay,
    required this.days,
  });

  double get totalBudget => totalBudgetMinor / 100.0;
  double get totalSpent => totalSpentMinor / 100.0;
  double get netRolloverBalance => netRolloverBalanceMinor / 100.0;
  int get remainingMinor => totalBudgetMinor - totalSpentMinor;

  /// The month without the Essentials budgets and the bills they paid: what is the user's to spend day by day.
  int get everydayBudgetMinor => totalBudgetMinor - essentialsBudgetMinor;
  int get everydaySpentMinor => totalSpentMinor - (essentialsBudgetMinor - essentialsLeftMinor);
  int get everydayLeftMinor => everydayBudgetMinor - everydaySpentMinor;
  DailyBudgetDay? get today => currentDay == 0 ? null : days[currentDay - 1];

  /// What can be spent today: today's allowance left, but never more than the
  /// month has left once spending recorded for later this month is counted and
  /// the Essentials bills still to come are kept aside.
  int? get safeTodayMinor {
    final left = today?.remainingMinor;
    return left == null || left <= everydayLeftMinor ? left : everydayLeftMinor;
  }
  String get status => remainingMinor == 0
      ? 'Exactly on budget'
      : remainingMinor > 0 ? 'Under Budget' : 'Over Budget';
}

/// Computes daily allowances, daily spending, and chronological rollovers
/// using exact integer minor units (paise/cents).
class DailySpendingCalculator {
  /// The Essentials (Needs) budgets by category: money kept for bills such as rent.
  static Map<int, int> essentialsOf(List<Budget> budgets) => {
        for (final b in budgets)
          if (b.groupName == 'Needs') b.categoryId: b.limitAmountMinor,
      };

  /// The [essentials] budgets are left out of the daily allowance, and spending within them does not use it:
  /// rent paid on the 1st is not a day's overspending. Spending above such a budget does count.
  static DailyBudgetMonthSummary calculate({
    required int year,
    required int month,
    required int monthlyBudgetMinor,
    required List<Transaction> transactions,
    int? categoryId,
    Map<int, int> essentials = const {},
    DateTime? referenceDate,
  }) {
    final ref = referenceDate ?? DateTime.now();
    final totalDays = DateTime(year, month + 1, 0).day;

    int effectiveToday;
    if (year == ref.year && month == ref.month) {
      effectiveToday = ref.day.clamp(1, totalDays);
    } else if (year < ref.year || (year == ref.year && month < ref.month)) {
      effectiveToday = totalDays; // Entire month is past
    } else {
      effectiveToday = 0; // Entire month is future
    }

    // Distribute monthly budget into base daily allowances deterministically
    final everydayMinor = monthlyBudgetMinor - essentials.values.fold<int>(0, (sum, minor) => sum + minor);
    // With only Essentials budgeted there is no other money to spread, so the whole budget is spread as before.
    final essentialsLeft = categoryId == null && everydayMinor > 0 ? {...essentials} : <int, int>{};
    final spreadMinor = essentialsLeft.isEmpty ? monthlyBudgetMinor : everydayMinor;
    final baseDailyMinor = spreadMinor ~/ totalDays;
    final remainderMinor = spreadMinor % totalDays;

    // Filter eligible expense transactions (where type == 'expense' and isBudgetIncluded == true)
    // Shared ledger rules: a card payment is an internal move; a total counts
    // top-level rows, a category counts split parts instead of their parent.
    final splitParents = LedgerRules.splitParentIds(transactions.map((t) => t.parentId));
    final eligibleTxs = transactions.where((tx) {
      if (tx.type != 'expense') return false;
      if (tx.effectiveDestinationAccountId != null || tx.isInternal) return false;
      if (categoryId == null ? tx.parentId != null : splitParents.contains(tx.id)) return false;
      if (!tx.isBudgetIncluded) return false;
      if (categoryId != null && tx.categoryId != categoryId) return false;
      return tx.date.year == year && tx.date.month == month;
    }).toList();
    if (essentialsLeft.isNotEmpty) eligibleTxs.sort((a, b) => a.date.compareTo(b.date)); // the first bills use the budget

    // Group transactions by day
    final Map<int, List<Transaction>> txsByDay = {};
    final Map<int, int> spendByDay = {};
    final Map<int, int> essentialsByDay = {};
    final Map<int, List<Transaction>> partsOf = {};
    for (final tx in transactions) {
      if (tx.parentId case final parent?) (partsOf[parent] ??= []).add(tx);
    }

    for (var tx in eligibleTxs) {
      final day = tx.date.day;
      txsByDay.putIfAbsent(day, () => []).add(tx);
      spendByDay[day] = (spendByDay[day] ?? 0) + tx.amountMinorUnits;
      for (final part in partsOf[tx.id] ?? [tx]) {
        final left = essentialsLeft[part.categoryId];
        if (left == null) continue;
        final paid = part.amountMinorUnits < left ? part.amountMinorUnits : left;
        essentialsLeft[part.categoryId] = left - paid;
        essentialsByDay[day] = (essentialsByDay[day] ?? 0) + paid;
      }
    }

    final List<DailyBudgetDay> days = [];
    int carriedIn = 0;
    int remainingThroughToday = 0;

    for (int day = 1; day <= totalDays; day++) {
      final date = DateTime(year, month, day);
      final baseAllowance = baseDailyMinor + (day <= remainderMinor ? 1 : 0);
      final dayTxs = txsByDay[day] ?? const [];

      if (day <= effectiveToday) {
        final available = baseAllowance + carriedIn;
        final spent = spendByDay[day] ?? 0;
        final essentialsSpent = essentialsByDay[day] ?? 0;
        final charged = spent - essentialsSpent;
        remainingThroughToday = available - charged;
        final carriedOut = day < totalDays ? remainingThroughToday : 0;

        final String dayStatus;
        if (charged < available) {
          dayStatus = 'under';
        } else if (charged == available) {
          dayStatus = 'at';
        } else {
          dayStatus = 'over';
        }

        days.add(DailyBudgetDay(
          date: date,
          dayNumber: day,
          baseAllowanceMinor: baseAllowance,
          carriedInMinor: carriedIn,
          availableMinor: available,
          actualSpentMinor: spent,
          essentialsSpentMinor: essentialsSpent,
          carriedOutMinor: carriedOut,
          status: dayStatus,
          transactions: dayTxs,
        ));

        carriedIn = carriedOut;
      } else {
        // Future day
        days.add(DailyBudgetDay(
          date: date,
          dayNumber: day,
          baseAllowanceMinor: baseAllowance,
          carriedInMinor: 0,
          availableMinor: baseAllowance,
          actualSpentMinor: spendByDay[day] ?? 0,
          essentialsSpentMinor: essentialsByDay[day] ?? 0,
          carriedOutMinor: 0,
          status: 'future',
          transactions: dayTxs,
        ));
      }
    }

    return DailyBudgetMonthSummary(
      totalBudgetMinor: monthlyBudgetMinor,
      totalSpentMinor: spendByDay.values.fold(0, (total, spent) => total + spent),
      netRolloverBalanceMinor: remainingThroughToday,
      essentialsBudgetMinor: monthlyBudgetMinor - spreadMinor,
      essentialsLeftMinor: essentialsLeft.values.fold(0, (sum, left) => sum + left),
      totalDays: totalDays,
      currentDay: effectiveToday,
      days: days,
    );
  }
}
