import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/utils/currency_formatter.dart';

void main() {
  test('INR compact thresholds round half up with a significant digit', () {
    const amounts = {
      0: '0',
      1: '1',
      50: '50',
      100: '100',
      999: '999',
      1000: '1K',
      1049: '1K',
      1050: '1.1K',
      1300: '1.3K',
      1500: '1.5K',
      9949: '9.9K',
      9950: '10K',
      10000: '10K',
      25000: '25K',
      99949: '99.9K',
      99950: '1L',
      99999: '1L',
      100000: '1L',
      150000: '1.5L',
      999949: '10L',
      999950: '10L',
      1000000: '10L',
      9999499: '99.9L',
      9999500: '1Cr',
      10000000: '1Cr',
    };
    for (final entry in amounts.entries) {
      final minor = entry.key * 100;
      expect(CurrencyFormatter.formatCompactMinorUnits(minor, 'INR'),
          '₹${entry.value}',
          reason: 'Positive ${entry.key}');
      if (minor > 0) {
        expect(CurrencyFormatter.formatCompactMinorUnits(-minor, 'INR'),
            '-₹${entry.value}',
            reason: 'Negative ${entry.key}');
      }
    }
  });

  test('paise rounding and signed SQLite integer extremes are deterministic',
      () {
    const amounts = {
      49: '₹0',
      50: '₹1',
      -49: '₹0',
      -50: '-₹1',
      99949: '₹999',
      99950: '₹1K',
      104999: '₹1K',
      105000: '₹1.1K',
      9223372036854775807: '₹9223372036.9Cr',
      -9223372036854775808: '-₹9223372036.9Cr',
    };
    for (final entry in amounts.entries) {
      expect(CurrencyFormatter.formatCompactMinorUnits(entry.key, 'INR'),
          entry.value);
    }
    expect(
        CurrencyFormatter.formatCompactMinorUnits(130000, 'USD',
            locale: 'en_US'),
        r'$1.3K');
  });
  test('full Indian currency keeps the last paise of a large amount', () {
    expect(
        CurrencyFormatter.formatMinorUnits(-9223372036854775808, 'INR',
            locale: 'en_IN'),
        '-₹92,23,37,20,36,85,47,758.08');
  });
  test('ledger amounts use a fixed hundredths scale for JPY and KWD', () {
    expect(CurrencyFormatter.formatLedgerMinorUnits(130000, 'JPY'), '¥1,300');
    expect(CurrencyFormatter.formatLedgerMinorUnits(130025, 'KWD'),
        'KD 1,300.250');
    expect(
        CurrencyFormatter.formatCompactMinorUnits(130000, 'JPY',
            locale: 'en_US'),
        '¥1.3K');
    expect(
        CurrencyFormatter.formatCompactMinorUnits(130000, 'KWD',
            locale: 'en_US'),
        'KD 1.3K');
  });
}
