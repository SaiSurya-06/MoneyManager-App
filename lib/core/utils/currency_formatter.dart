import 'package:intl/intl.dart';

import 'money.dart';

class CurrencyFormatter {
  /// Rounds amount according to currency exponent.
  static double roundAmount(double amount, [String currencyCode = 'INR']) {
    return Money.fromMajorUnits(amount, currencyCode).toMajorUnits();
  }

  /// Formats major unit amount with the correct symbol and decimal digits according to currency rules.
  static String format(double amount, String currencyCode, {String? locale}) {
    return Money.fromMajorUnits(amount, currencyCode).format(locale: locale);
  }

  /// Formats exact integer minor units directly.
  static String formatMinorUnits(int minorUnits, String currencyCode,
      {String? locale}) {
    if (currencyCode.toUpperCase() == 'INR' && locale == 'en_IN') {
      final whole = _indianDecimal.format((minorUnits ~/ 100).abs());
      final paise = minorUnits.remainder(100).abs().toString().padLeft(2, '0');
      final sign = minorUnits < 0 ? '-' : '';
      return '$sign₹$whole.$paise';
    }
    return Money.fromMinorUnits(minorUnits, currencyCode)
        .format(locale: locale);
  }

  /// Formats ledger amounts, whose stored scale is always 100 units per major unit.
  static String formatLedgerMinorUnits(int minorUnits, String currencyCode) {
    if (currencyCode.toUpperCase() == 'INR') {
      return formatMinorUnits(minorUnits, 'INR', locale: 'en_IN');
    }
    return format(minorUnits / 100, currencyCode);
  }

  /// Formats compact calendar amounts from the ledger’s fixed hundredths.
  static String formatCompactMinorUnits(int minorUnits, String currencyCode,
      {String? locale}) {
    final code = currencyCode.toUpperCase();
    if (code != 'INR') {
      return NumberFormat.compactCurrency(
        locale: locale,
        symbol: getSymbol(code),
        decimalDigits: 0,
      ).format(minorUnits / 100);
    }

    // BigInt also handles the magnitude of the smallest signed SQLite integer.
    final amount = BigInt.from(minorUnits).abs();
    BigInt roundBy(int divisor) {
      final unit = BigInt.from(divisor);
      return (amount + unit ~/ BigInt.two) ~/ unit;
    }

    final whole = roundBy(100);
    final sign = minorUnits < 0 && whole != BigInt.zero ? '-' : '';
    if (whole < BigInt.from(1000)) return '$sign₹$whole';

    final (suffix, divisor) = amount >= _crorePromotion
        ? ('Cr', 100000000)
        : amount >= _lakhPromotion
            ? ('L', 1000000)
            : ('K', 10000);
    var tenths = roundBy(divisor);
    // Keep the specified crore cutoff even when lakh rounding reaches 100.0.
    if (suffix == 'L' && tenths == BigInt.from(1000)) {
      tenths = BigInt.from(999);
    }
    final units = tenths ~/ BigInt.from(10);
    final digit = tenths.remainder(BigInt.from(10));
    final separator = (locale == null || locale == 'en_IN'
            ? _indianDecimal
            : NumberFormat.decimalPattern(locale))
        .symbols
        .DECIMAL_SEP;
    final fraction = digit == BigInt.zero ? '' : '$separator$digit';
    return '$sign₹$units$fraction$suffix';
  }

  static final _indianDecimal = NumberFormat.decimalPattern('en_IN');
  static final _crorePromotion = BigInt.from(999950000);
  static final _lakhPromotion = BigInt.from(9995000);

  /// Returns the currency symbol for the given currency code.
  static String getSymbol(String currencyCode) {
    return Money.getSymbol(currencyCode);
  }
}
