import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/credit_cards/card_billing.dart';
import 'package:money_manager/models/account.dart';
import 'package:money_manager/pages/accounts/account_card.dart';
import 'package:money_manager/providers/card_billing_provider.dart';

void main() {
  final day = DateTime.utc(2026, 12, 2);
  Account card(
          {int outstanding = 9034401,
          int billed = 5546100,
          double? limit = 102000}) =>
      Account(
        id: 1,
        name: 'HSBC',
        type: 'Credit Card',
        balance: -outstanding / 100,
        openingBalanceMinor: -outstanding,
        limitAmount: limit,
        icon: 'credit_card',
        color: '#D4AF37',
        isShared: false,
        createdAt: day,
        billingConfiguration: BillingConfiguration(
          enabled: true,
          initialOutstanding: outstanding,
          initialBilled: billed,
          initialDue: billed > 0 ? DateTime.utc(2026, 12, 5) : null,
          rules: [BillingRule(day, 21, 5)],
        ).encode(),
      );

  Future<void> mount(WidgetTester tester, Account account,
      {bool dark = false, double scale = 1, bool configured = true}) async {
    await tester.pumpWidget(ProviderScope(
      key: ValueKey(account),
      overrides: [
        if (configured)
          cardBillingProvider((account, day)).overrideWith(
            (_) async => CardBilling.calculate(account, [], day),
          ),
      ],
      child: MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SizedBox(
                width: 320,
                child: AccountCard(
                  account: account,
                  currency: 'INR',
                  onTap: () {},
                  billingDay: configured ? day : null,
                )),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final dark in [false, true]) {
    testWidgets('HSBC amounts, accessible segments and 2× text, dark=$dark',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await mount(tester, card(), dark: dark, scale: 2);
      expect(find.text('Remaining limit'), findsOneWidget);
      expect(find.text('₹11,655.99'), findsOneWidget);
      expect(find.text('Billed: ₹55,461.00 — Due December 5, 2026'),
          findsOneWidget);
      expect(find.text('Unbilled: ₹34,883.01'), findsOneWidget);
      expect(find.text('Total outstanding: ₹90,344.01'), findsOneWidget);
      expect(find.text('Utilized: 89% of ₹102,000.00'), findsOneWidget);
      expect(
          find.bySemanticsLabel(
            'Credit limit breakdown. Billed 54.37%, unbilled 34.20%, available credit 11.43%.',
          ),
          findsOneWidget);
      final bar = find.byType(CreditLimitSegments);
      final width = tester.getSize(bar).width;
      final segments = find.descendant(of: bar, matching: find.byType(Row));
      final row = tester.widget<Row>(segments);
      final (billed, unbilled) =
          (row.children[0] as SizedBox, row.children[1] as SizedBox);
      expect(billed.width! / width, closeTo(5546100 / 10200000, 1e-8));
      expect(unbilled.width! / width, closeTo(3488301 / 10200000, 1e-8));
      expect((width - billed.width! - unbilled.width!) / width,
          closeTo(1165599 / 10200000, 1e-8));
      semantics.dispose();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('legacy card retains the original progress bar', (tester) async {
    await mount(tester, card().copyWith(billingConfiguration: null),
        configured: false);
    expect(find.text('Pending payment: ₹90,344.01'), findsOneWidget);
    expect(find.byType(AnimatedCreditProgressBar), findsOneWidget);
    expect(find.byType(CreditLimitSegments), findsNothing);
  });

  testWidgets('zero, credit and exceeded limits remain truthful',
      (tester) async {
    await mount(tester, card(outstanding: 0, billed: 0));
    expect(find.text('Total outstanding: ₹0.00'), findsOneWidget);
    expect(
        tester
            .widget<CreditLimitSegments>(find.byType(CreditLimitSegments))
            .available,
        1);
    await mount(tester, card(outstanding: -12345, billed: 0));
    expect(find.text('Credit balance: ₹123.45'), findsOneWidget);
    expect(find.text('₹102,000.00'), findsOneWidget);
    await mount(tester, card(outstanding: 12000000, billed: 11000000));
    expect(find.text('Total outstanding: ₹120,000.00'), findsOneWidget);
    expect(find.text('Utilized: 118% of ₹102,000.00'), findsOneWidget);
    expect(
        tester
            .widget<CreditLimitSegments>(find.byType(CreditLimitSegments))
            .available,
        0);
    expect(tester.takeException(), isNull);
  });

  for (final invalid in <double?>[
    null,
    0,
    -1,
    .001,
    double.infinity,
    double.nan
  ]) {
    testWidgets('invalid limit $invalid retains the split without a ratio',
        (tester) async {
      await mount(tester, card(limit: invalid));
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('Total outstanding: ₹90,344.01'), findsOneWidget);
      expect(find.byType(CreditLimitSegments), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
