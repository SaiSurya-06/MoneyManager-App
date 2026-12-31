import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../../../widgets/common/empty_state.dart';
import '../../../widgets/common/glassmorphism_card.dart';
import '../../../widgets/common/segment_track.dart';
import '../../../widgets/common/skeleton_loader.dart';
import '../../../widgets/common/status_pill.dart';
import '../../../providers/analytics_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/money.dart';
import '../../../core/utils/motion.dart';
import '../../../theme/app_theme.dart';
import 'summary_cards.dart' show netWorthVisibleProvider;

/// Axis limits that always contain the whole line, also when every value is negative (#106).
@visibleForTesting
({double min, double max}) netWorthChartBounds(double minY, double maxY) {
  if (minY == maxY) {
    return minY < 0 ? (min: minY * 1.5, max: 0) : (min: 0, max: maxY > 0 ? maxY * 1.5 : 100);
  }
  final pad = (maxY - minY) * 0.1;
  return (min: minY < 0 ? minY - pad : 0, max: maxY + pad);
}

/// About four labels over the plotted range. The range reaches down to zero for positive
/// balances, so the spacing comes from it and not from the spread of the data (Audit v2 #106).
double netWorthChartInterval(({double min, double max}) bounds) {
  final range = bounds.max - bounds.min;
  return range > 4 ? (range / 4).roundToDouble() : 1.0;
}

/// Y-axis text in the user's currency; rupees use K, L and Cr (AN-14). fl_chart labels the axis
/// min, max and every multiple of [interval]. On a narrow range far from zero two gridlines can
/// round to the same compact text, so the whole axis then shows the largest unit whose tenth fits
/// in [interval], with a decimal only when the unit is wider than [interval].
@visibleForTesting
String chartAxisLabel(double value, ({double min, double max}) bounds, double interval, String currency) {
  String compact(double v) =>
      CurrencyFormatter.formatCompactMinorUnits(Money.fromMajorUnits(v, currency).minorUnits, currency);
  final grid = [
    for (var k = (bounds.min / interval).ceil(); k * interval <= bounds.max; k++) compact(k * interval),
  ];
  if (grid.toSet().length == grid.length) return compact(value);
  // The units formatCompactMinorUnits uses.
  final units = currency.toUpperCase() == 'INR'
      ? const [(10000000, 'Cr'), (100000, 'L'), (1000, 'K'), (1, '')]
      : const [(1000000000, 'B'), (1000000, 'M'), (1000, 'K'), (1, '')];
  final (unit, suffix) = units.firstWhere((u) => u.$1 / 10 <= interval);
  final amount = (value.abs() / unit).toStringAsFixed(unit <= interval ? 0 : 1);
  return '${value < 0 ? '-' : ''}${CurrencyFormatter.getSymbol(currency)}$amount$suffix';
}

/// fl_chart also labels the two ends of an axis. An end this close to a gridline would print over that line's label.
@visibleForTesting
bool axisEndIsCrowded(double value, ({double min, double max}) bounds, double interval) {
  final past = value / interval % 1; // 0 on a gridline
  return (value == bounds.max && past > 0.01 && past < 0.8) || (value == bounds.min && past > 0.2 && past < 0.99);
}

class ChartSection extends ConsumerStatefulWidget {
  final List<MonthlyComparison> monthlyData;
  final List<CategorySpending> categoryData;
  final List<CategorySpending> incomeCategoryData;
  final List<CategorySpending> personCategoryData;
  final List<CategorySpending> personIncomeCategoryData;
  final List<NetWorthPoint> netWorthData;
  final bool isLoading;

  const ChartSection({
    super.key,
    required this.monthlyData,
    required this.categoryData,
    required this.incomeCategoryData,
    required this.personCategoryData,
    required this.personIncomeCategoryData,
    required this.netWorthData,
    required this.isLoading,
  });

  @override
  ConsumerState<ChartSection> createState() => _ChartSectionState();
}

class _ChartSectionState extends ConsumerState<ChartSection> with SingleTickerProviderStateMixin {
  int _activeTab = 0; // 0: Net Worth, 1: Income vs Exp, 2: Categories
  bool _isIncomePie = false;
  bool _showDataList = false;
  int? _day; // the day under the finger on the net worth line
  int? _month; // the month tapped on the bars; the running one until then
  final _tableScroll = ScrollController();
  final _personsScroll = ScrollController();

  /// Draws the active chart in: the line runs, the bars rise, the ring closes.
  late final _reveal = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  bool _seen = false;
  ScrollPosition? _page;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _page?.removeListener(_revealOnceSeen);
    _page = Scrollable.maybeOf(context)?.position;
    if (!_seen) {
      _page?.addListener(_revealOnceSeen);
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealOnceSeen());
    }
  }

  @override
  void didUpdateWidget(ChartSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_seen) WidgetsBinding.instance.addPostFrameCallback((_) => _revealOnceSeen());
  }

  /// The charts stand below the first screen, so they wait until they are scrolled into view.
  void _revealOnceSeen() {
    if (_seen || !mounted || widget.isLoading) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    if (box.localToGlobal(Offset.zero).dy > MediaQuery.sizeOf(context).height * 0.75) return;
    _seen = true;
    _page?.removeListener(_revealOnceSeen);
    _play();
  }

  void _play() => MediaQuery.disableAnimationsOf(context) ? _reveal.value = 1 : _reveal.forward(from: 0);

  /// How far the part of the entrance between [begin] and [end] has come.
  double _drawn([double begin = 0, double end = 1]) =>
      Interval(begin, end, curve: Curves.easeOutCubic).transform(_reveal.value);

  /// fl_chart's own easing between two sets of figures; off while the entrance sets every frame itself.
  Duration get _settle => _reveal.isCompleted ? const Duration(milliseconds: 200) : Duration.zero;

  @override
  void dispose() {
    _page?.removeListener(_revealOnceSeen);
    _reveal.dispose();
    _tableScroll.dispose();
    _personsScroll.dispose();
    super.dispose();
  }

  String get _currency => ref.read(authProvider).profile?.preferredCurrency ?? 'USD';

  String _money(double v) =>
      CurrencyFormatter.format(v, _currency, locale: _currency == 'INR' ? 'en_IN' : null);

  /// An exact net worth stays covered until the eye button above has checked the PIN.
  bool _worthVisible = false;
  String _worth(double v) => _worthVisible ? _money(v) : '••••••';

  String _compact(double v) =>
      CurrencyFormatter.formatCompactMinorUnits(Money.fromMajorUnits(v, _currency).minorUnits, _currency);

  @override
  Widget build(BuildContext context) {
    _worthVisible = ref.watch(netWorthVisibleProvider);
    if (widget.isLoading) {
      return const GlassmorphismCard(
        child: SkeletonLoader(height: 224, borderRadius: 12),
      );
    }

    return GlassmorphismCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Chart Tabs selector and Accessibility view toggle
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  children: [
                    _buildTabSelector(0, 'Account net worth'),
                    _buildTabSelector(1, 'Monthly'),
                    _buildTabSelector(2, 'Categories'),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(
                  _showDataList ? Icons.show_chart : Icons.accessibility_new,
                  color: AppPalette.of(context).muted,
                  size: 20,
                ),
                onPressed: () {
                  setState(() => _showDataList = !_showDataList);
                  if (!_showDataList) _play();
                },
                tooltip: _showDataList ? 'Show Chart' : 'Show Data Table (Accessible)',
              ),
            ],
          ),
          const SizedBox(height: 16),
          AnimatedSize(
            duration: entranceDuration(context),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _showDataList
                ? AspectRatio(aspectRatio: 1.5, child: _buildAccessibleDataList())
                : AnimatedBuilder(animation: _reveal, builder: (context, _) => _buildActiveChart()),
          ),
        ],
      ),
    );
  }

  Widget _buildTabSelector(int index, String label) => ChoiceChip(
        label: Text(label),
        showCheckmark: false,
        selected: _activeTab == index,
        onSelected: (_) {
          if (_activeTab == index) return;
          setState(() {
            _activeTab = index;
            _day = _month = null;
          });
          _play();
        },
      );

  /// Axis text, an axis name and a legend entry.
  TextStyle? get _axisStyle => Theme.of(context).textTheme.labelSmall;

  /// Room for axis text grows with the phone's text size.
  double _room(double size) => MediaQuery.textScalerOf(context).scale(size);

  /// A hairline at every label of the amount axis.
  FlGridData _grid(double interval) => FlGridData(
        drawVerticalLine: false,
        horizontalInterval: interval,
        getDrawingHorizontalLine: (_) => FlLine(color: AppPalette.of(context).line, strokeWidth: 1),
      );

  FlBorderData get _baseline => FlBorderData(
        border: Border(bottom: BorderSide(color: AppPalette.of(context).muted.withValues(alpha: 0.5))),
      );

  static const _noTitles = AxisTitles(sideTitles: SideTitles(showTitles: false));

  AxisTitles _amountTitles(double interval) => AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: _room(52),
          interval: interval,
          getTitlesWidget: (value, meta) {
            final bounds = (min: meta.min, max: meta.max);
            if (axisEndIsCrowded(value, bounds, meta.appliedInterval)) return const SizedBox();
            return SideTitleWidget(
              axisSide: meta.axisSide,
              child: Text(chartAxisLabel(value, bounds, meta.appliedInterval, _currency), style: _axisStyle),
            );
          },
        ),
      );

  Widget _buildActiveChart() => switch (_activeTab) {
        0 => _buildLineChart(),
        1 => _buildBarChart(),
        _ => _buildPieChart(),
      };

  /// The figure a chart is about, above it: it follows the finger, and counts up on the entrance.
  Widget _headline(String label, double amount, String caption, {Widget? pill, String Function(double)? format}) {
    final text = Theme.of(context).textTheme;
    final show = format ?? _money;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: text.labelMedium),
        const SizedBox(height: 4),
        Semantics(
          label: show(amount),
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(show(amount * _drawn(0, 0.8)), style: text.headlineMedium),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [if (pill != null) pill, Text(caption, style: text.bodySmall)],
        ),
      ],
    );
  }

  /// A named figure under or over a chart, with the mark that stands for it there.
  Widget _figure(String label, String value, {Color? mark, String? note}) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (mark != null) ...[
              Container(width: 8, height: 8, decoration: BoxDecoration(color: mark, shape: BoxShape.circle)),
              const SizedBox(width: 4),
            ],
            Expanded(child: Text(label, style: text.labelMedium)),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: text.titleSmall)),
        if (note != null) Text(note, style: text.bodySmall),
      ],
    );
  }

  Widget _figures(List<Widget> figures) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [for (final figure in figures) Expanded(child: figure)],
      );

  // 1. Net Worth Trend (Line Chart)
  Widget _buildLineChart() {
    final data = widget.netWorthData;
    if (data.isEmpty) {
      return const EmptyState('No transaction history available.');
    }

    final palette = AppPalette.of(context);
    var high = 0, low = 0;
    for (var i = 1; i < data.length; i++) {
      if (data[i].amount > data[high].amount) high = i;
      if (data[i].amount < data[low].amount) low = i;
    }
    final last = data.length - 1;
    final bounds = netWorthChartBounds(data[low].amount, data[high].amount);
    final yInterval = netWorthChartInterval(bounds);

    // The line up to where the entrance has come, its tip between two days.
    final tip = last * _drawn();
    final spots = [
      for (var i = 0; i <= tip.floor(); i++) FlSpot(i.toDouble(), data[i].amount),
      if (tip % 1 > 0)
        FlSpot(tip, data[tip.floor()].amount + (data[tip.ceil()].amount - data[tip.floor()].amount) * (tip % 1)),
    ];

    final shown = (_day ?? last).clamp(0, last);
    final change = data[shown].amount - data.first.amount;
    final share = [
      if (_worthVisible) '${change > 0 ? '+' : ''}${_compact(change)}',
      if (data.first.amount != 0) '${(change / data.first.amount.abs() * 100).abs().toStringAsFixed(1)}%',
    ].join(' · ');
    final day = DateFormat('d MMM');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _headline(
          'Account net worth',
          data[shown].amount,
          _day == null ? 'since ${day.format(data.first.date)}' : 'on ${day.format(data[shown].date)}, since ${day.format(data.first.date)}',
          format: _worth,
          pill: change == 0
              ? const StatusPill('No change')
              : StatusPill(
                  share.isEmpty ? (change > 0 ? 'Up' : 'Down') : share,
                  icon: change > 0 ? Icons.arrow_upward : Icons.arrow_downward,
                  color: change > 0 ? palette.income : palette.expense,
                ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: Padding(
            padding: const EdgeInsets.only(right: 8), // half of the last date
            child: LineChart(
              duration: _settle,
              LineChartData(
                minX: 0,
                maxX: mathMax(1, last.toDouble()),
                minY: bounds.min,
                maxY: bounds.max + yInterval * 0.02, // past the top label, or it gets no gridline
                gridData: _grid(yInterval),
                titlesData: FlTitlesData(
                  topTitles: _noTitles,
                  rightTitles: _noTitles,
                  leftTitles: _amountTitles(yInterval),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: _room(24),
                      interval: mathMax(1.0, (data.length / 5 * _room(1)).floorToDouble()),
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 ||
                            idx > last ||
                            axisEndIsCrowded(value, (min: meta.min, max: meta.max), meta.appliedInterval)) {
                          return const SizedBox();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(day.format(data[idx].date), style: _axisStyle),
                        );
                      },
                    ),
                  ),
                ),
                borderData: _baseline,
                extraLinesData: ExtraLinesData(horizontalLines: [
                  if (bounds.min < 0 && bounds.max > 0)
                    HorizontalLine(y: 0, color: palette.muted.withValues(alpha: 0.5), strokeWidth: 1),
                ]),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    preventCurveOverShooting: true, // the line must not show a balance that never was
                    gradient: LinearGradient(colors: [palette.gold.withValues(alpha: 0.6), palette.gold]),
                    barWidth: 2.5,
                    isStrokeCapRound: true,
                    shadow: Shadow(color: AppColors.gold.withValues(alpha: 0.4), blurRadius: 8),
                    dotData: FlDotData(
                      // Only the days the figures below name, and today at the end of the line.
                      checkToShowDot: (spot, _) => spot.x == high || spot.x == low || spot.x == last,
                      getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                        radius: spot.x == last ? 5 : 4,
                        color: palette.gold,
                        strokeWidth: 2,
                        strokeColor: palette.raised,
                      ),
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        colors: [
                          AppColors.gold.withValues(alpha: 0.28),
                          AppColors.gold.withValues(alpha: 0),
                        ],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchSpotThreshold: 40,
                  touchCallback: (event, response) {
                    final spot = event.isInterestedForInteractions ? response?.lineBarSpots?.firstOrNull : null;
                    final touched = spot?.x.round();
                    if (touched == _day) return;
                    if (touched != null) HapticFeedback.selectionClick();
                    setState(() => _day = touched);
                  },
                  getTouchedSpotIndicator: (_, indexes) => [
                    for (final _ in indexes)
                      TouchedSpotIndicatorData(
                        FlLine(color: palette.muted, strokeWidth: 1),
                        FlDotData(
                          getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                            radius: 6,
                            color: palette.gold,
                            strokeWidth: 3,
                            strokeColor: palette.raised,
                          ),
                        ),
                      ),
                  ],
                  // The headline above reads out the day, where the finger does not cover it.
                  touchTooltipData: LineTouchTooltipData(getTooltipItems: (spots) => [for (final _ in spots) null]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _figures([
          _figure('Highest', _worth(data[high].amount), note: day.format(data[high].date)),
          _figure('Lowest', _worth(data[low].amount), note: day.format(data[low].date)),
        ]),
      ],
    );
  }

  // 2. Monthly Income vs Expenses (Bar Chart)
  Widget _buildBarChart() {
    final data = widget.monthlyData;
    if (data.isEmpty) {
      return const EmptyState('No comparison data.');
    }

    final palette = AppPalette.of(context);

    double maxVal = 0.0;
    for (var d in data) {
      if (d.income > maxVal) maxVal = d.income;
      if (d.expense > maxVal) maxVal = d.expense;
    }
    if (maxVal == 0) maxVal = 100;
    final yInterval = mathMax(1.0, (maxVal / 4).roundToDouble());
    final top = maxVal * 1.15;

    final shown = (_month ?? data.length - 1).clamp(0, data.length - 1);
    final month = data[shown];
    final saved = month.income - month.expense;

    // Finished months only: the running one would pull the average down.
    final past = [for (final d in data.take(data.length - 1)) if (d.expense > 0) d.expense];
    final average = past.isEmpty ? null : past.reduce((a, b) => a + b) / past.length;

    String? against(double now, double before, String name) {
      if (before <= 0) return null;
      final percent = ((now - before) / before * 100).round();
      return percent == 0 ? 'Same as $name' : '${percent.abs()}% ${percent > 0 ? 'more' : 'less'} than $name';
    }

    final before = shown > 0 ? data[shown - 1] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _headline(
          '${saved < 0 ? 'Overspent' : 'Saved'} in ${month.month}',
          saved.abs(),
          'Tap a month to see its figures',
          pill: month.income > 0
              ? StatusPill(
                  '${(saved.abs() / month.income * 100).round()}% of income',
                  icon: saved < 0 ? Icons.arrow_downward : Icons.arrow_upward,
                  color: saved < 0 ? palette.expense : palette.income,
                )
              : null,
        ),
        const SizedBox(height: 16),
        _figures([
          _figure('Income', _money(month.income),
              mark: palette.incomeMark, note: before == null ? null : against(month.income, before.income, before.month)),
          _figure('Expenses', _money(month.expense),
              mark: palette.expenseMark,
              note: before == null ? null : against(month.expense, before.expense, before.month)),
        ]),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: BarChart(
            swapAnimationDuration: _settle,
            BarChartData(
              maxY: top,
              barGroups: [
                for (final (i, d) in data.indexed)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 2,
                    barRods: [
                      for (final (amount, color) in [(d.income, palette.incomeMark), (d.expense, palette.expenseMark)])
                        BarChartRodData(
                          // One month after the other.
                          toY: amount * _drawn(0.4 * i / data.length, 0.6 + 0.4 * (i + 1) / data.length),
                          color: color.withValues(alpha: i == shown ? 1 : 0.5),
                          width: 12,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          backDrawRodData: BackgroundBarChartRodData(
                            show: true,
                            toY: top,
                            color: i == shown ? palette.goldTint.withValues(alpha: 0.12) : Colors.transparent,
                          ),
                        ),
                    ],
                  ),
              ],
              gridData: _grid(yInterval),
              titlesData: FlTitlesData(
                topTitles: _noTitles,
                rightTitles: _noTitles,
                leftTitles: _amountTitles(yInterval),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: _room(24),
                    getTitlesWidget: (value, meta) {
                      final idx = value.toInt();
                      if (idx < 0 || idx >= data.length) {
                        return const SizedBox();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          data[idx].month,
                          style: idx == shown
                              ? _axisStyle?.copyWith(color: palette.gold, fontWeight: FontWeight.w600)
                              : _axisStyle,
                        ),
                      );
                    },
                  ),
                ),
              ),
              borderData: _baseline,
              extraLinesData: ExtraLinesData(horizontalLines: [
                if (average != null)
                  HorizontalLine(y: average, color: palette.muted, strokeWidth: 1.5, dashArray: const [6, 4]),
              ]),
              barTouchData: BarTouchData(
                allowTouchBarBackDraw: true, // anywhere in the month's column
                touchExtraThreshold: const EdgeInsets.symmetric(horizontal: 8),
                touchCallback: (event, response) {
                  final touched = response?.spot?.touchedBarGroupIndex;
                  if (touched == null || touched == shown) return;
                  HapticFeedback.selectionClick();
                  setState(() => _month = touched);
                },
                touchTooltipData: BarTouchTooltipData(getTooltipItem: (_, __, ___, ____) => null),
              ),
            ),
          ),
        ),
        if (average != null) ...[
          const SizedBox(height: 8),
          Text('- - -  Average spending of past months: ${_money(average)}',
              textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }

  // 3. Category Spending (Donut Chart)
  Widget _buildPieChart() {
    final palette = AppPalette.of(context);
    final parts = [
      ('Categories', _isIncomePie ? widget.incomeCategoryData : widget.categoryData),
      ('Persons', _isIncomePie ? widget.personIncomeCategoryData : widget.personCategoryData),
    ].where((part) => part.$2.isNotEmpty).toList();

    void show(bool income) {
      if (_isIncomePie == income) return;
      setState(() => _isIncomePie = income);
      _play();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Income vs Expense Segmented Control for Categories
        SegmentTrack([
          (label: 'Expenses', selected: !_isIncomePie, color: palette.expense, onTap: () => show(false)),
          (label: 'Income', selected: _isIncomePie, color: palette.income, onTap: () => show(true)),
        ]),
        const SizedBox(height: 16),
        if (parts.isEmpty) EmptyState(_isIncomePie ? 'No income this month.' : 'No expenses this month.'),
        for (final (i, (title, data)) in parts.indexed) ...[
          if (i > 0) const Divider(height: 32),
          _Breakdown(
            key: ValueKey('$title $_isIncomePie'),
            title: title,
            data: data,
            drawn: _drawn(),
            settle: _settle,
            money: _money,
          ),
        ],
      ],
    );
  }

  /// One titled half of the categories tab's data table.
  Widget _half(String title, List<CategorySpending> data, String empty, Widget Function(List<CategorySpending>) build) {
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        Text(title, style: text.labelMedium),
        const SizedBox(height: 4),
        Expanded(child: data.isEmpty ? Center(child: Text(empty, style: text.bodySmall)) : build(data)),
      ],
    );
  }

  /// The rows of a data table; its scrollbar stays, so that a cut-off row does not look like the last one.
  Widget _rows(ScrollController controller, int count, IndexedWidgetBuilder row) => Scrollbar(
        controller: controller,
        thumbVisibility: true,
        child: ListView.builder(
          controller: controller,
          padding: const EdgeInsets.only(right: 8), // the scrollbar's own strip
          itemCount: count,
          itemBuilder: row,
        ),
      );

  Widget _buildAccessibleDataList() {
    final text = Theme.of(context).textTheme;
    final palette = AppPalette.of(context);
    final authState = ref.read(authProvider);
    final currency = authState.profile?.preferredCurrency ?? 'USD';

    if (_activeTab == 0) {
      if (widget.netWorthData.isEmpty) {
        return const EmptyState('No net worth history available.');
      }
      return _rows(_tableScroll, widget.netWorthData.length, (context, idx) {
        final point = widget.netWorthData[idx];
        final dateStr = '${point.date.day}/${point.date.month}/${point.date.year}';
        return ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text('Date: $dateStr', style: text.bodyMedium),
          trailing: Text(_worth(point.amount), style: text.titleSmall),
        );
      });
    } else if (_activeTab == 1) {
      if (widget.monthlyData.isEmpty) {
        return const EmptyState('No comparison data.');
      }
      return _rows(_tableScroll, widget.monthlyData.length, (context, idx) {
        final data = widget.monthlyData[idx];
        return ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(data.month, style: text.titleSmall),
          subtitle: Text('Income: ${CurrencyFormatter.format(data.income, currency)}',
              style: text.bodyMedium?.copyWith(color: palette.income)),
          trailing: Text('Expense: ${CurrencyFormatter.format(data.expense, currency)}',
              style: text.bodyMedium?.copyWith(color: palette.expense)),
        );
      });
    } else {
      final activeCategories = _isIncomePie ? widget.incomeCategoryData : widget.categoryData;
      final activePersons = _isIncomePie ? widget.personIncomeCategoryData : widget.personCategoryData;

      return Row(
        children: [
          Expanded(child: _half('Categories', activeCategories, 'No data', (data) => _shareList(data, _tableScroll))),
          const VerticalDivider(width: 16),
          Expanded(child: _half('Persons', activePersons, 'No data', (data) => _shareList(data, _personsScroll))),
        ],
      );
    }
  }

  Widget _shareList(List<CategorySpending> data, ScrollController controller) {
    final text = Theme.of(context).textTheme;
    return _rows(controller, data.length, (context, idx) {
      final item = data[idx];
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(
                item.categoryName,
                overflow: TextOverflow.ellipsis,
                style: text.bodySmall?.copyWith(color: AppPalette.of(context).ink),
              ),
            ),
            Text('${item.percentage.toStringAsFixed(0)}%', style: text.bodySmall),
          ],
        ),
      );
    });
  }

  // Math utils
  double mathMax(double a, double b) => a > b ? a : b;
}

/// A ring of shares with its total in the middle, and under it every share by name, amount and percentage.
/// Touching a share, on the ring or in the list, lifts it and reads it out in the middle.
class _Breakdown extends StatefulWidget {
  const _Breakdown({
    super.key,
    required this.title,
    required this.data,
    required this.drawn,
    required this.settle,
    required this.money,
  });

  final String title;
  final List<CategorySpending> data;
  final double drawn;
  final Duration settle;
  final String Function(double) money;

  @override
  State<_Breakdown> createState() => _BreakdownState();
}

class _BreakdownState extends State<_Breakdown> {
  int? _picked;
  bool _all = false;

  static Color _color(CategorySpending item) =>
      Color(int.tryParse('0xFF${item.colorHex.replaceAll("#", "")}') ?? 0xFF757575);

  void _pick(int? index) {
    if (index == _picked) return;
    HapticFeedback.selectionClick();
    setState(() => _picked = index);
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = AppPalette.of(context);
    final data = widget.data;
    final drawn = widget.drawn;
    final total = data.fold(0.0, (sum, item) => sum + item.amount);

    // More than eight slices cannot be told apart, so the smallest share one.
    final rest = data.length > 8 ? data.sublist(7) : const <CategorySpending>[];
    final slices = rest.isEmpty
        ? data
        : [
            ...data.take(7),
            CategorySpending(
              categoryName: '${rest.length} others',
              amount: rest.fold(0.0, (sum, item) => sum + item.amount),
              percentage: rest.fold(0.0, (sum, item) => sum + item.percentage),
              colorHex: '757575',
            ),
          ];
    final rows = _all ? data : slices;
    final picked = _picked == null || _picked! >= slices.length ? null : slices[_picked!];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: text.titleSmall),
        const SizedBox(height: 8),
        SizedBox(
          height: 184,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                swapAnimationDuration: widget.settle,
                PieChartData(
                  startDegreeOffset: -90,
                  centerSpaceRadius: 60,
                  sectionsSpace: slices.length > 1 ? 2 : 0,
                  borderData: FlBorderData(show: false),
                  sections: [
                    for (final (i, item) in slices.indexed)
                      PieChartSectionData(
                        value: item.amount * drawn,
                        color: _color(item).withValues(alpha: picked == null || i == _picked ? 1 : 0.35),
                        radius: i == _picked ? 30 : 22,
                        showTitle: false,
                      ),
                    // The part of the ring that is still to be drawn.
                    if (drawn < 1)
                      PieChartSectionData(
                          value: total * (1 - drawn), color: Colors.transparent, radius: 22, showTitle: false),
                  ],
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      if (event is! FlTapUpEvent) return;
                      final index = response?.touchedSection?.touchedSectionIndex ?? -1;
                      _pick(index < 0 || index >= slices.length || index == _picked ? null : index);
                    },
                  ),
                ),
              ),
              IgnorePointer(
                child: SizedBox(
                  width: 104,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(picked?.categoryName ?? 'Total',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: text.labelMedium),
                      Semantics(
                        label: widget.money(picked?.amount ?? total),
                        excludeSemantics: true,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(widget.money((picked?.amount ?? total) * drawn), style: text.titleMedium),
                        ),
                      ),
                      if (picked != null) Text('${picked.percentage.toStringAsFixed(1)}%', style: text.labelMedium),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final (i, item) in rows.indexed)
          _row(item, mathMin(i, slices.length - 1), palette, text),
        if (rest.isNotEmpty)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(_all ? 'Show less' : 'Show all ${data.length}'),
          ),
      ],
    );
  }

  static int mathMin(int a, int b) => a < b ? a : b;

  Widget _row(CategorySpending item, int slice, AppPalette palette, TextTheme text) => InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _pick(slice == _picked ? null : slice),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(color: _color(item), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item.categoryName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: slice == _picked ? text.titleSmall : text.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(widget.money(item.amount), style: text.titleSmall),
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(40),
                    child: Text('${item.percentage.toStringAsFixed(0)}%', textAlign: TextAlign.end, style: text.bodySmall),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: LinearProgressIndicator(
                  value: (item.percentage / 100 * widget.drawn).clamp(0.0, 1.0),
                  color: _color(item),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ),
      );
}
