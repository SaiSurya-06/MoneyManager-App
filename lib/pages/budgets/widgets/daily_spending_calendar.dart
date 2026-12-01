import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/analytics/daily_budget_calculator.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../models/category.dart';
import '../../../providers/accounts_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/budgets_provider.dart';
import '../../../providers/categories_provider.dart';
import '../../../providers/money_intelligence_provider.dart';
import '../../../providers/planning_state_provider.dart';
import '../../../providers/transactions_provider.dart';
import '../../../widgets/common/glassmorphism_card.dart';

class DailySpendingCalendar extends ConsumerStatefulWidget {
  const DailySpendingCalendar({super.key});

  @override
  ConsumerState<DailySpendingCalendar> createState() =>
      _DailySpendingCalendarState();
}

class _DailySpendingCalendarState extends ConsumerState<DailySpendingCalendar> {
  int? _selectedCategoryId;
  bool _isAgendaView = false;

  DateTime get _selectedMonthDate =>
      DateTime.parse('${ref.read(budgetsProvider).selectedMonth}-01');

  void _shiftMonth(int offset) {
    final current = _selectedMonthDate;
    final next = DateTime(current.year, current.month + offset);
    final month = DateFormat('yyyy-MM').format(next);
    ref.read(planningStateProvider.notifier).changeMonth(month);
    ref.read(budgetsProvider.notifier).selectMonth(month);
    ref.read(moneyIntelligenceProvider.notifier).selectMonth(month);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final currency = ref.watch(
            authProvider.select((state) => state.profile?.preferredCurrency)) ??
        'INR';

    final budgetsState = ref.watch(budgetsProvider);
    final categories =
        ref.watch(categoriesProvider.select((state) => state.categories));
    final transactions =
        ref.watch(transactionsProvider.select((state) => state.transactions));
    final accounts =
        ref.watch(accountsProvider.select((state) => state.accounts));

    final accountMap = {for (var a in accounts) a.id: a.name};
    final categoryMap = {for (var c in categories) c.id: c.name};

    // Determine the monthly budget for the selected month and category
    int monthlyBudgetMinor = 0;

    if (_selectedCategoryId == null) {
      // Overall monthly budget: sum of all category budgets for this month
      for (var b in budgetsState.budgets) {
        monthlyBudgetMinor += b.limitAmountMinor;
      }
      // If no category budgets are configured, check planning state
      if (monthlyBudgetMinor == 0) {
        final plan = ref.watch(planningStateProvider);
        final totalNeedsWants = (plan.salary + plan.otherIncome) *
            ((plan.needsPct + plan.wantsPct) / 100.0);
        monthlyBudgetMinor = (totalNeedsWants * 100).toInt();
      }
    } else {
      final b = budgetsState.budgets
          .where((b) => b.categoryId == _selectedCategoryId)
          .firstOrNull;
      monthlyBudgetMinor = b?.limitAmountMinor ?? 0;
    }

    // Calculate daily breakdown using exact minor units
    final summary = DailySpendingCalculator.calculate(
      year: _selectedMonthDate.year,
      month: _selectedMonthDate.month,
      monthlyBudgetMinor: monthlyBudgetMinor,
      transactions: transactions,
      categoryId: _selectedCategoryId,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Month Selector & View Toggle Header
        _buildMonthHeader(
            textColor, MediaQuery.textScalerOf(context).scale(12) > 16),

        const SizedBox(height: 12),

        // 2. Category Filter Chips Row
        _buildCategoryFilterRow(categories, isDark),

        const SizedBox(height: 14),

        // 3. Monthly Summary Card
        _buildMonthlySummaryCard(summary, currency, textColor),

        const SizedBox(height: 16),

        // 4. Calendar Grid or Agenda View
        if (_isAgendaView || MediaQuery.textScalerOf(context).scale(12) > 16)
          _buildAgendaView(summary, currency, isDark, accountMap, categoryMap)
        else
          _buildCalendarGridView(
              summary, currency, isDark, textColor, accountMap, categoryMap),
      ],
    );
  }

  Widget _buildMonthHeader(Color textColor, bool useLargeTextList) {
    final monthTitle = DateFormat('MMMM yyyy').format(_selectedMonthDate);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _shiftMonth(-1),
              tooltip: 'Previous month',
            ),
            Expanded(
              child: Text(monthTitle,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  )),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _shiftMonth(1),
              tooltip: 'Next month',
            ),
          ],
        ),
        if (useLargeTextList)
          const Text('List view')
        else
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                  label: const Text('Calendar'),
                  selected: !_isAgendaView,
                  onSelected: (_) => setState(() => _isAgendaView = false)),
              ChoiceChip(
                  label: const Text('List'),
                  selected: _isAgendaView,
                  onSelected: (_) => setState(() => _isAgendaView = true)),
            ],
          ),
      ],
    );
  }

  Widget _buildCategoryFilterRow(List<Category> categories, bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('All Categories'),
            selected: _selectedCategoryId == null,
            onSelected: (selected) {
              if (selected) setState(() => _selectedCategoryId = null);
            },
            selectedColor: const Color(0xFFE53935).withValues(alpha: 0.2),
            labelStyle: TextStyle(
              fontSize: 12,
              fontWeight: _selectedCategoryId == null
                  ? FontWeight.bold
                  : FontWeight.normal,
              color:
                  _selectedCategoryId == null ? const Color(0xFFE53935) : null,
            ),
          ),
          const SizedBox(width: 8),
          ...categories
              .where((c) => c.type == 'expense' || c.type == 'both')
              .map((cat) {
            final isSelected = _selectedCategoryId == cat.id;
            return Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: ChoiceChip(
                label: Text(cat.name),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() {
                    _selectedCategoryId = selected ? cat.id : null;
                  });
                },
                selectedColor: const Color(0xFFE53935).withValues(alpha: 0.2),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? const Color(0xFFE53935) : null,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMonthlySummaryCard(
    DailyBudgetMonthSummary summary,
    String currency,
    Color textColor,
  ) {
    final remaining = summary.totalBudgetMinor - summary.totalSpentMinor;
    String format(int minor) => CurrencyFormatter.format(
          minor / 100,
          currency,
          locale: currency == 'INR' ? 'en_IN' : null,
        );
    final hasBudget = summary.totalBudgetMinor > 0;

    return GlassmorphismCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Monthly spending',
              style: Theme.of(context).textTheme.titleMedium),
          if (!hasBudget)
            const Text(
                'Set a monthly budget in Plan to see how much you can spend.'),
          if (summary.currentDay == 0)
            const Text('This month has yet to start.'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 12,
            children: [
              if (hasBudget)
                _buildSummaryMetric(
                    'Planned', format(summary.totalBudgetMinor), textColor),
              _buildSummaryMetric('Eligible spending',
                  format(summary.totalSpentMinor), textColor),
              if (hasBudget)
                _buildSummaryMetric(
                    remaining < 0 ? 'Over budget' : 'Remaining',
                    format(remaining.abs()),
                    remaining < 0
                        ? Theme.of(context).colorScheme.error
                        : textColor),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
              'Rollover carries unused allowance to the next day. Overspending reduces the next day’s allowance.'),
        ],
      ),
    );
  }

  Widget _buildSummaryMetric(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }

  Widget _buildCalendarGridView(
    DailyBudgetMonthSummary summary,
    String currency,
    bool isDark,
    Color textColor,
    Map<int?, String> accountMap,
    Map<int?, String> categoryMap,
  ) {
    final compactAmount = NumberFormat.compactCurrency(
      locale: currency == 'INR' ? 'en_IN' : null,
      symbol: CurrencyFormatter.getSymbol(currency),
      decimalDigits: 0,
    );
    final firstDayOfWeek =
        DateTime(_selectedMonthDate.year, _selectedMonthDate.month, 1)
            .weekday; // 1 = Mon, 7 = Sun
    final offset = firstDayOfWeek - 1; // 0 to 6

    const weekDays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Column(
      children: [
        // Weekday Headers
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: weekDays.map((d) {
            return Expanded(
              child: Center(
                child: Text(
                  d,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                      color: Colors.grey),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 8),

        // Calendar Grid
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: offset + summary.totalDays,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
            childAspectRatio: 0.85,
          ),
          itemBuilder: (context, index) {
            if (index < offset) {
              return const SizedBox.shrink(); // Empty padding for first week
            }
            final dayIndex = index - offset;
            final day = summary.days[dayIndex];
            return _buildDayCell(context, day, currency, isDark, textColor,
                accountMap, categoryMap, compactAmount.format(day.actualSpent));
          },
        ),
      ],
    );
  }

  Widget _buildDayCell(
    BuildContext context,
    DailyBudgetDay day,
    String currency,
    bool isDark,
    Color textColor,
    Map<int?, String> accountMap,
    Map<int?, String> categoryMap,
    String compactAmount,
  ) {
    final Color cellColor;
    final Color badgeColor;

    if (day.isFuture) {
      cellColor = isDark
          ? Colors.white.withValues(alpha: 0.04)
          : Colors.black.withValues(alpha: 0.03);
      badgeColor = Colors.grey;
    } else if (day.isAtBudget) {
      badgeColor = Theme.of(context).colorScheme.primary;
      cellColor = badgeColor.withValues(alpha: 0.12);
    } else if (day.isUnderBudget) {
      cellColor = const Color(0xFF43A047).withValues(alpha: 0.12);
      badgeColor = const Color(0xFF43A047);
    } else {
      cellColor = const Color(0xFFE53935).withValues(alpha: 0.12);
      badgeColor = const Color(0xFFE53935);
    }

    final isToday = DateUtils.isSameDay(day.date, DateTime.now());
    final status = day.isFuture ? 'Future date' : '${day.status} budget';
    return Semantics(
      label:
          '${DateFormat.yMMMd().format(day.date)}, $status, ${CurrencyFormatter.format(day.actualSpent, currency)} spent',
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showDayDetail(
            context, day, currency, isDark, accountMap, categoryMap),
        child: Container(
          decoration: BoxDecoration(
            color: cellColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isToday ? badgeColor : Colors.transparent,
              width: isToday ? 2 : 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${day.dayNumber}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: day.isFuture ? Colors.grey : textColor,
                    ),
                  ),
                  if (!day.isFuture)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: badgeColor,
                      ),
                    ),
                ],
              ),
              if (!day.isFuture) ...[
                Text(
                  compactAmount,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAgendaView(
    DailyBudgetMonthSummary summary,
    String currency,
    bool isDark,
    Map<int?, String> accountMap,
    Map<int?, String> categoryMap,
  ) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: summary.days.length,
      itemBuilder: (context, index) {
        final day = summary.days[index];
        final status = day.isFuture ? 'Future date' : '${day.status} budget';
        final amount = CurrencyFormatter.format(day.actualSpent, currency);
        return ListTile(
          title: Text(DateFormat('EEEE, MMM d').format(day.date)),
          subtitle: Text(day.isFuture ? status : '$amount spent · $status'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showDayDetail(
              context, day, currency, isDark, accountMap, categoryMap),
        );
      },
    );
  }

  void _showDayDetail(
    BuildContext context,
    DailyBudgetDay day,
    String currency,
    bool isDark,
    Map<int?, String> accountMap,
    Map<int?, String> categoryMap,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E1E2E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          builder: (context, scrollController) {
            return Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20.0, vertical: 16.0),
              child: ListView(
                controller: scrollController,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    DateFormat('EEEE, MMMM d, yyyy').format(day.date),
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Inter'),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    day.isFuture ? 'Future date' : 'Daily spending',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                  const SizedBox(height: 16),

                  // Financial Breakdown Grid
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF161625)
                          : const Color(0xFFF7F7F9),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: [
                        _buildBreakdownRow(
                            'Base Daily Allowance',
                            CurrencyFormatter.format(
                                day.baseAllowance, currency)),
                        const Divider(height: 14),
                        _buildBreakdownRow('Previous day’s rollover',
                            CurrencyFormatter.format(day.carriedIn, currency)),
                        const Divider(height: 14),
                        _buildBreakdownRow('Total available',
                            CurrencyFormatter.format(day.available, currency),
                            isBold: true),
                        const Divider(height: 14),
                        _buildBreakdownRow('Eligible spending',
                            CurrencyFormatter.format(day.actualSpent, currency),
                            color: const Color(0xFFE53935)),
                        const Divider(height: 14),
                        _buildBreakdownRow(
                          'Remaining after spending',
                          CurrencyFormatter.format(
                              day.available - day.actualSpent, currency),
                        ),
                        const Divider(height: 14),
                        _buildBreakdownRow(
                          'Carried to the next day',
                          CurrencyFormatter.format(day.carriedOut, currency),
                          isBold: true,
                          color: day.carriedOutMinor >= 0
                              ? const Color(0xFF43A047)
                              : const Color(0xFFE53935),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Transaction List
                  Text(
                    'Transactions (${day.transactions.length})',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),

                  if (day.transactions.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20.0),
                      child: Center(
                        child: Text(
                          'No budget-deductible expenses logged on this day.',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ),
                    )
                  else
                    ...day.transactions.map((tx) {
                      final accName = accountMap[tx.accountId] ?? 'Account';
                      final catName = categoryMap[tx.categoryId] ?? 'Category';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color:
                              isDark ? const Color(0xFF161625) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: Colors.grey.withValues(alpha: 0.15)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.arrow_downward,
                                color: Color(0xFFE53935), size: 16),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tx.title,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12)),
                                  Text('$catName • $accName',
                                      style: const TextStyle(
                                          fontSize: 10, color: Colors.grey)),
                                ],
                              ),
                            ),
                            Text(
                              CurrencyFormatter.format(tx.amount, currency),
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                  color: Color(0xFFE53935)),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildBreakdownRow(String label, String value,
      {bool isBold = false, Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
            child: Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            color: color,
            fontFamily: 'Inter',
          ),
        )),
      ],
    );
  }
}
