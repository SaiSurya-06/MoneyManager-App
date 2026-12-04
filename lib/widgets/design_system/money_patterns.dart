import 'package:flutter/material.dart';

import '../../theme/design_system.dart';
import 'money_components.dart';

class MoneyHero extends StatelessWidget {
  const MoneyHero({
    super.key,
    required this.label,
    required this.amount,
    required this.detail,
    this.trailing,
  });
  final String label, amount, detail;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.elevatedSurface,
        borderRadius: BorderRadius.circular(MoneyShape.hero),
      ),
      child: Padding(
        padding: const EdgeInsets.all(MoneySpacing.lg),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(label,
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: tokens.secondaryText))),
            if (trailing != null) trailing!,
          ]),
          const SizedBox(height: MoneySpacing.sm),
          MoneyAmount(amount),
          const SizedBox(height: MoneySpacing.xs),
          Text(detail,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: tokens.secondaryText)),
        ]),
      ),
    );
  }
}

class MoneyAccountSummary extends StatelessWidget {
  const MoneyAccountSummary({
    super.key,
    required this.name,
    required this.type,
    required this.amount,
    required this.icon,
    this.onTap,
  });
  final String name, type, amount;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MoneyCard(
        onTap: onTap,
        semanticLabel: '$name, $type, $amount',
        child: Row(children: [
          Icon(icon, size: 28),
          const SizedBox(width: MoneySpacing.md),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(name, style: Theme.of(context).textTheme.titleSmall),
                Text(type, style: Theme.of(context).textTheme.bodySmall),
                MoneyAmount(amount,
                    style: Theme.of(context).textTheme.titleLarge),
              ])),
        ]),
      );
}

class MoneyBillingSummary extends StatelessWidget {
  const MoneyBillingSummary({
    super.key,
    required this.name,
    required this.outstanding,
    required this.billed,
    required this.unbilled,
    required this.available,
    required this.creditLimit,
    required this.statementCycle,
    required this.dueLabel,
    required this.utilization,
    this.onPay,
  });
  final String name,
      outstanding,
      billed,
      unbilled,
      available,
      creditLimit,
      statementCycle,
      dueLabel;
  final MoneyUtilizationBar utilization;
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context) => MoneyCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name, style: Theme.of(context).textTheme.titleMedium),
          Text(statementCycle, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: MoneySpacing.sm),
          const Text('Total outstanding'),
          MoneyAmount(outstanding),
          const SizedBox(height: MoneySpacing.sm),
          utilization,
          const SizedBox(height: MoneySpacing.sm),
          _MoneyPair('Billed · $dueLabel', billed),
          _MoneyPair('Unbilled', unbilled),
          _MoneyPair('Available credit', available),
          _MoneyPair('Credit limit', creditLimit),
          if (onPay != null) ...[
            const SizedBox(height: MoneySpacing.sm),
            FilledButton(onPressed: onPay, child: const Text('Pay card')),
          ],
        ]),
      );
}

class _MoneyPair extends StatelessWidget {
  const _MoneyPair(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: MoneySpacing.xs),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label)),
          Expanded(
              child: Text(value, textAlign: TextAlign.end, softWrap: true)),
        ]),
      );
}

class MoneyFilterChip extends StatelessWidget {
  const MoneyFilterChip(
      {super.key,
      required this.label,
      required this.selected,
      required this.onSelected});
  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) => FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: onSelected,
        materialTapTargetSize: MaterialTapTargetSize.padded,
      );
}

class MoneyPeriodSelector extends StatelessWidget {
  const MoneyPeriodSelector(
      {super.key,
      required this.label,
      required this.onPrevious,
      required this.onNext});
  final String label;
  final VoidCallback? onPrevious, onNext;

  @override
  Widget build(BuildContext context) => Row(children: [
        MoneyIconAction(
            icon: Icons.chevron_left,
            label: 'Previous period',
            onPressed: onPrevious),
        Expanded(
            child: Text(label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium)),
        MoneyIconAction(
            icon: Icons.chevron_right, label: 'Next period', onPressed: onNext),
      ]);
}

class MoneyChartLegend extends StatelessWidget {
  const MoneyChartLegend({super.key, required this.entries});
  final Map<String, Color> entries;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: MoneySpacing.md,
        runSpacing: MoneySpacing.xs,
        children: [
          for (final entry in entries.entries)
            Row(mainAxisSize: MainAxisSize.min, children: [
              ExcludeSemantics(
                  child:
                      Icon(Icons.square_rounded, size: 12, color: entry.value)),
              const SizedBox(width: MoneySpacing.xxs),
              Text(entry.key),
            ]),
        ],
      );
}

class MoneySearchField extends StatelessWidget {
  const MoneySearchField(
      {super.key,
      required this.controller,
      required this.onChanged,
      this.hint = 'Search'});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search),
        ),
      );
}

class MoneyComposer extends StatelessWidget {
  const MoneyComposer(
      {super.key,
      required this.controller,
      required this.onSend,
      this.hint = 'Ask about your money'});
  final TextEditingController controller;
  final VoidCallback? onSend;
  final String hint;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(MoneySpacing.xs),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
                child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              decoration: InputDecoration(hintText: hint),
            )),
            const SizedBox(width: MoneySpacing.xs),
            MoneyIconAction(
                icon: Icons.arrow_upward,
                label: 'Send message',
                onPressed: onSend),
          ]),
        ),
      );
}

class MoneyLoadingState extends StatelessWidget {
  const MoneyLoadingState({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        label: label,
        child: MoneyStatePanel(
            icon: Icons.hourglass_top, title: label, message: ''),
      );
}

class MoneyConfirmation extends StatelessWidget {
  const MoneyConfirmation({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.onConfirm,
    required this.onCancel,
  });
  final String title, message, confirmLabel;
  final VoidCallback onConfirm, onCancel;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: onCancel, child: const Text('Cancel')),
          FilledButton(onPressed: onConfirm, child: Text(confirmLabel)),
        ],
      );
}

/// Uses a list when seven 48 dp touch targets cannot fit side by side.
class MoneyCalendarPicker extends StatelessWidget {
  const MoneyCalendarPicker(
      {super.key,
      required this.days,
      required this.leadingWeekdays,
      required this.selectedDay,
      required this.onSelect});
  final int days;
  final int leadingWeekdays;
  final int selectedDay;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < 7 * MoneySpacing.touch || largeText) {
        return Column(
          children: [
            for (var day = 1; day <= days; day++)
              ListTile(
                minTileHeight: MoneySpacing.touch,
                selected: day == selectedDay,
                title: Text('Day $day'),
                onTap: () => onSelect(day),
              ),
          ],
        );
      }
      return GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var offset = 0; offset < leadingWeekdays; offset++)
            const SizedBox.shrink(),
          for (var day = 1; day <= days; day++)
            MoneyCalendarCell(
              day: day,
              selected: day == selectedDay,
              onTap: () => onSelect(day),
            ),
        ],
      );
    });
  }
}

/// Motion primitive for newly migrated surfaces. A stable key on [child] marks
/// an actual state change, so unrelated provider rebuilds do not replay it.
class MoneyStateTransition extends StatelessWidget {
  const MoneyStateTransition(
      {super.key, required this.child, this.duration = MoneyMotion.message});
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: MoneyMotion.effective(context, duration),
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: child,
      );
}
