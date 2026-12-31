import 'package:flutter/material.dart';

import '../../../core/utils/currency_formatter.dart';
import '../../../theme/app_theme.dart';

/// An amount of the plan, from hundredths, in the app's currency.
String planAmount(int minor) => CurrencyFormatter.format(minor / 100, CurrencyFormatter.displayCurrency,
    locale: CurrencyFormatter.displayCurrency == 'INR' ? 'en_IN' : null);

/// What is left of a cap in words. A share like 33.33% leaves a few paise that whole amounts cannot fill.
String allocationStatus(int leftMinor) => leftMinor.abs() < 100
    ? 'Fully allocated'
    : leftMinor > 0
        ? '${planAmount(leftMinor)} left to allocate'
        : '${planAmount(-leftMinor)} over';

/// How much of [capMinor] the category limits use, and what is left or over. It follows every keystroke.
class AllocationMeter extends StatelessWidget {
  const AllocationMeter({
    super.key,
    required this.title,
    required this.capLabel,
    required this.allocatedMinor,
    required this.capMinor,
    this.icon,
  });

  final String title, capLabel;
  final int allocatedMinor, capMinor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final palette = AppPalette.of(context);
    final left = capMinor - allocatedMinor;
    final (mark, color) = left.abs() < 100
        ? (Icons.check_circle, palette.income)
        : left > 0
            ? (Icons.pie_chart_outline, palette.gold)
            : (Icons.error_outline, palette.expense);
    final used = capMinor > 0 ? (allocatedMinor / capMinor).clamp(0.0, 1.0) : (allocatedMinor > 0 ? 1.0 : 0.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 20, color: palette.gold), const SizedBox(width: 8)],
            Expanded(child: Text(title, style: text.titleSmall)),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text('$capLabel ${planAmount(capMinor)}', style: text.labelMedium),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TweenAnimationBuilder<double>(
          tween: Tween(end: used),
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) => ExcludeSemantics(
            child: LinearProgressIndicator(
              value: value,
              minHeight: 8,
              color: left.abs() < 100 ? palette.incomeMark : (left < 0 ? palette.expenseMark : AppColors.gold),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text('${planAmount(allocatedMinor)} allocated', style: text.labelLarge),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(mark, size: 16, color: color),
                const SizedBox(width: 4),
                Flexible(child: Text(allocationStatus(left), style: text.titleSmall?.copyWith(color: color))),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
