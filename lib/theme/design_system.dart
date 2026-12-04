import 'package:flutter/material.dart';

@immutable
class MoneyDesignTokens extends ThemeExtension<MoneyDesignTokens> {
  const MoneyDesignTokens({
    required this.background,
    required this.surface,
    required this.elevatedSurface,
    required this.primaryText,
    required this.secondaryText,
    required this.accentText,
    required this.income,
    required this.expense,
    required this.information,
    required this.billed,
    required this.unbilled,
    required this.availableCredit,
    required this.decorativeBorder,
    required this.controlBorder,
    required this.focusBorder,
  });

  final Color background, surface, elevatedSurface, primaryText, secondaryText;
  final Color accentText, income, expense, information, billed, unbilled;
  final Color availableCredit, decorativeBorder, controlBorder, focusBorder;

  static MoneyDesignTokens forBrightness(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return MoneyDesignTokens(
      background: dark ? const Color(0xFF101114) : const Color(0xFFFAF9F6),
      surface: dark ? const Color(0xFF1A1C21) : Colors.white,
      elevatedSurface: dark ? const Color(0xFF24272E) : const Color(0xFFF2F0EB),
      primaryText: dark ? const Color(0xFFF5F5F7) : const Color(0xFF17191F),
      secondaryText: dark ? const Color(0xFFA5A8B2) : const Color(0xFF626873),
      accentText: dark ? const Color(0xFFFFD98B) : const Color(0xFF795900),
      income: dark ? const Color(0xFF79D6AC) : const Color(0xFF176747),
      expense: dark ? const Color(0xFFFF8A92) : const Color(0xFFA8343E),
      information: dark ? const Color(0xFF8BB5FF) : const Color(0xFF365C9E),
      billed: dark ? const Color(0xFFFF8A92) : const Color(0xFFA8343E),
      unbilled: const Color(0xFFF5B800),
      availableCredit: dark ? const Color(0xFF555963) : const Color(0xFFE3E1DB),
      decorativeBorder:
          dark ? const Color(0xFF32353D) : const Color(0xFFE3E1DB),
      controlBorder: dark ? const Color(0xFF8D919B) : const Color(0xFF646A74),
      focusBorder: dark ? const Color(0xFFFFD98B) : const Color(0xFF795900),
    );
  }

  static MoneyDesignTokens of(BuildContext context) =>
      Theme.of(context).extension<MoneyDesignTokens>() ??
      forBrightness(Theme.of(context).brightness);

  @override
  MoneyDesignTokens copyWith({
    Color? background,
    Color? surface,
    Color? elevatedSurface,
    Color? primaryText,
    Color? secondaryText,
    Color? accentText,
    Color? income,
    Color? expense,
    Color? information,
    Color? billed,
    Color? unbilled,
    Color? availableCredit,
    Color? decorativeBorder,
    Color? controlBorder,
    Color? focusBorder,
  }) =>
      MoneyDesignTokens(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        elevatedSurface: elevatedSurface ?? this.elevatedSurface,
        primaryText: primaryText ?? this.primaryText,
        secondaryText: secondaryText ?? this.secondaryText,
        accentText: accentText ?? this.accentText,
        income: income ?? this.income,
        expense: expense ?? this.expense,
        information: information ?? this.information,
        billed: billed ?? this.billed,
        unbilled: unbilled ?? this.unbilled,
        availableCredit: availableCredit ?? this.availableCredit,
        decorativeBorder: decorativeBorder ?? this.decorativeBorder,
        controlBorder: controlBorder ?? this.controlBorder,
        focusBorder: focusBorder ?? this.focusBorder,
      );

  @override
  MoneyDesignTokens lerp(ThemeExtension<MoneyDesignTokens>? other, double t) {
    if (other is! MoneyDesignTokens) return this;
    Color blend(Color a, Color b) => Color.lerp(a, b, t)!;
    return MoneyDesignTokens(
      background: blend(background, other.background),
      surface: blend(surface, other.surface),
      elevatedSurface: blend(elevatedSurface, other.elevatedSurface),
      primaryText: blend(primaryText, other.primaryText),
      secondaryText: blend(secondaryText, other.secondaryText),
      accentText: blend(accentText, other.accentText),
      income: blend(income, other.income),
      expense: blend(expense, other.expense),
      information: blend(information, other.information),
      billed: blend(billed, other.billed),
      unbilled: blend(unbilled, other.unbilled),
      availableCredit: blend(availableCredit, other.availableCredit),
      decorativeBorder: blend(decorativeBorder, other.decorativeBorder),
      controlBorder: blend(controlBorder, other.controlBorder),
      focusBorder: blend(focusBorder, other.focusBorder),
    );
  }
}

abstract final class MoneySpacing {
  static const xxs = 4.0, xs = 8.0, sm = 12.0, md = 16.0, lg = 24.0, xl = 32.0;
  static const touch = 48.0;
}

abstract final class MoneyShape {
  static const control = 12.0, card = 20.0, hero = 26.0;
}

abstract final class MoneyElevation {
  static const none = 0.0;
  static const raised = 1.0;
  static const overlay = 4.0;
}

abstract final class MoneyIcons {
  static const dashboard = Icons.space_dashboard_outlined;
  static const ledger = Icons.receipt_long_outlined;
  static const accounts = Icons.account_balance_wallet_outlined;
  static const moneyMap = Icons.map_outlined;
  static const more = Icons.grid_view_outlined;
  static const visibility = Icons.visibility_outlined;
  static const visibilityOff = Icons.visibility_off_outlined;
}

@immutable
class MoneyChartPalette {
  const MoneyChartPalette(
      {required this.trend,
      required this.income,
      required this.expense,
      required this.guide});
  final Color trend, income, expense, guide;

  factory MoneyChartPalette.of(BuildContext context) {
    final tokens = MoneyDesignTokens.of(context);
    return MoneyChartPalette(
      trend: tokens.accentText,
      income: tokens.income,
      expense: tokens.expense,
      guide: tokens.controlBorder,
    );
  }
}

abstract final class MoneyMotion {
  static const button = Duration(milliseconds: 90);
  static const navigation = Duration(milliseconds: 150);
  static const message = Duration(milliseconds: 180);
  static const month = Duration(milliseconds: 200);
  static const card = Duration(milliseconds: 220);
  static const sheet = Duration(milliseconds: 250);
  static const chart = Duration(milliseconds: 300);

  static Duration effective(BuildContext context, Duration duration) =>
      MediaQuery.of(context).disableAnimations ? Duration.zero : duration;
}

abstract final class MoneyLayout {
  static int columns(double width) => width < 360
      ? 1
      : width < 600
          ? 2
          : 3;
  static double maxContentWidth(double width) => width < 720 ? width : 720;
}
