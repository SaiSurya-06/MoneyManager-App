import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../theme/design_system.dart';

class MoneyAmount extends StatelessWidget {
  const MoneyAmount(this.text, {super.key, this.style, this.semanticLabel});
  final String text;
  final TextStyle? style;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return Semantics(
      label: semanticLabel ?? text,
      child: ExcludeSemantics(
        child: Text(
          text,
          softWrap: true,
          style:
              (style ?? Theme.of(context).textTheme.headlineMedium)?.copyWith(
            color: style?.color ?? tokens.primaryText,
            fontFamily: 'Manrope',
            fontFamilyFallback: const ['Noto Sans Devanagari'],
            fontFeatures: const [FontFeature.tabularFigures()],
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class MoneyCard extends StatelessWidget {
  const MoneyCard({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.elevated = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    final card = Container(
      padding: const EdgeInsets.all(MoneySpacing.md),
      decoration: BoxDecoration(
        color: elevated ? tokens.elevatedSurface : tokens.surface,
        borderRadius: BorderRadius.circular(MoneyShape.card),
        border: Border.all(color: tokens.decorativeBorder),
      ),
      child: child,
    );
    if (onTap == null) return card;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MoneyShape.card),
        child: card,
      ),
    );
  }
}

class MoneyMetric extends StatelessWidget {
  const MoneyMetric(
      {super.key,
      required this.label,
      required this.value,
      this.detail,
      this.icon,
      this.onTap});
  final String label, value;
  final String? detail;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return MoneyCard(
      onTap: onTap,
      semanticLabel: '$label, $value${detail == null ? '' : ', $detail'}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) Icon(icon, color: tokens.accentText),
          Text(label,
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: tokens.secondaryText)),
          const SizedBox(height: MoneySpacing.xs),
          MoneyAmount(value),
          if (detail != null) ...[
            const SizedBox(height: MoneySpacing.xs),
            Text(detail!,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: tokens.secondaryText)),
          ],
        ],
      ),
    );
  }
}

class MoneySectionHeader extends StatelessWidget {
  const MoneySectionHeader(this.title, {super.key, this.action});
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
              child:
                  Text(title, style: Theme.of(context).textTheme.titleMedium)),
          if (action != null) action!,
        ],
      );
}

class MoneyTransactionRow extends StatelessWidget {
  const MoneyTransactionRow({
    super.key,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.icon,
    this.onTap,
  });
  final String title, subtitle, amount;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return ListTile(
      minTileHeight: MoneySpacing.touch,
      leading: Icon(icon, color: tokens.accentText),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .42),
        child: Text(
          amount,
          textAlign: TextAlign.end,
          softWrap: true,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: amount.startsWith('-') ? tokens.expense : tokens.income,
            fontFamily: 'Manrope',
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      onTap: onTap,
    );
  }
}

class MoneyUtilizationBar extends StatelessWidget {
  const MoneyUtilizationBar({
    super.key,
    required this.billedFraction,
    required this.unbilledFraction,
    required this.availableFraction,
    required this.label,
  });
  final double billedFraction, unbilledFraction, availableFraction;
  final String label;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    double safe(double value) => value.isFinite ? math.max(0, value) : 0;
    final billed = safe(billedFraction);
    final unbilled = safe(unbilledFraction);
    final available = safe(availableFraction);
    final total = billed + unbilled + available;
    final scale = total > 1 ? 1 / total : 1.0;
    final pieces = <Widget>[];
    void add(double value, Color color) {
      if (value > 0) {
        pieces.add(Expanded(
          flex: math.max(1, (value * scale * 10000).round()),
          child: ColoredBox(color: color),
        ));
      }
    }

    add(billed, tokens.billed);
    add(unbilled, tokens.unbilled);
    add(available, tokens.availableCredit);
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(MoneyShape.control),
          child: SizedBox(
            height: 12,
            child: Row(
                children: pieces.isEmpty
                    ? [
                        Expanded(
                            child: ColoredBox(color: tokens.availableCredit))
                      ]
                    : pieces),
          ),
        ),
      ),
    );
  }
}

class MoneyChartFrame extends StatelessWidget {
  const MoneyChartFrame(
      {super.key, required this.title, required this.child, this.description});
  final String title;
  final Widget child;
  final String? description;

  @override
  Widget build(BuildContext context) => MoneyCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (description != null)
              Text(description!, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: MoneySpacing.sm),
            RepaintBoundary(child: child),
          ],
        ),
      );
}

class MoneyStatePanel extends StatelessWidget {
  const MoneyStatePanel(
      {super.key,
      required this.icon,
      required this.title,
      required this.message,
      this.action});
  final IconData icon;
  final String title, message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MoneySpacing.lg),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 32, color: tokens.accentText),
          const SizedBox(height: MoneySpacing.sm),
          Text(title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: MoneySpacing.xs),
          Text(message,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: tokens.secondaryText)),
          if (action != null) ...[
            const SizedBox(height: MoneySpacing.md),
            action!
          ],
        ]),
      ),
    );
  }
}

class MoneyIconAction extends StatelessWidget {
  const MoneyIconAction(
      {super.key,
      required this.icon,
      required this.label,
      required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
        tooltip: label,
        constraints: const BoxConstraints(
            minWidth: MoneySpacing.touch, minHeight: MoneySpacing.touch),
        icon: Icon(icon),
        onPressed: onPressed,
      );
}

class MoneyChatBubble extends StatelessWidget {
  const MoneyChatBubble(
      {super.key, required this.message, required this.isUser});
  final String message;
  final bool isUser;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints:
            BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .82),
        child: MoneyCard(
          elevated: isUser,
          child: Text(message,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: tokens.primaryText)),
        ),
      ),
    );
  }
}

class MoneyCalendarCell extends StatelessWidget {
  const MoneyCalendarCell(
      {super.key,
      required this.day,
      required this.onTap,
      this.selected = false,
      this.today = false});
  final int day;
  final VoidCallback onTap;
  final bool selected, today;

  @override
  Widget build(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return Semantics(
      selected: selected,
      label: 'Day $day${today ? ', today' : ''}',
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
              minWidth: MoneySpacing.touch, minHeight: MoneySpacing.touch),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? tokens.elevatedSurface : tokens.surface,
            border: Border.all(
                color: selected ? tokens.focusBorder : tokens.decorativeBorder,
                width: selected ? 2 : 1),
            borderRadius: BorderRadius.circular(MoneyShape.control),
          ),
          child:
              Text(day.toString(), style: TextStyle(color: tokens.primaryText)),
        ),
      ),
    );
  }
}
