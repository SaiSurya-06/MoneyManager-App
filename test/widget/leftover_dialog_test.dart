import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/utils/currency_formatter.dart';
import 'package:money_manager/models/account.dart';
import 'package:money_manager/pages/budgets/widgets/leftover_dialog.dart';
import 'package:money_manager/providers/accounts_provider.dart';
import 'package:money_manager/providers/transactions_provider.dart';
import 'package:money_manager/theme/app_theme.dart';

import 'ledger_widget_support.dart';

class _Transactions extends TestTransactions {
  _Transactions(Ref ref) : super(ref, []);

  final transfers = <({int from, int? to, double amount, String type})>[];

  @override
  Future<bool> addTransaction({
    required int accountId,
    required int categoryId,
    required String title,
    required double amount,
    required String type,
    required DateTime date,
    String? note,
    required String recurrence,
    DateTime? recurrenceEndDate,
    required bool isPrivate,
    String tags = '',
    int? transferToAccountId,
    bool isBudgetIncluded = true,
  }) async {
    transfers.add((from: accountId, to: transferToAccountId, amount: amount, type: type));
    return true;
  }
}

void main() {
  const storage = FlutterSecureStorage();
  late _Transactions txs;

  Account account(int id, String name, String type, double balance) =>
      testBank().copyWith(id: id, name: name, type: type, balance: balance);

  final bank = account(1, 'HDFC', 'Bank', 5000);
  final fund = account(2, 'Emergency Fund', 'Savings', 0);

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    CurrencyFormatter.displayCurrency = 'INR';
  });
  tearDown(() => CurrencyFormatter.displayCurrency = 'USD');

  /// Opens the question for [minor] left over in December 2026.
  Future<void> ask(WidgetTester tester, List<Account> accounts, {int minor = 120050, double textScale = 1}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        accountsProvider.overrideWith((_) => TestAccounts(accounts)),
        transactionsProvider.overrideWith((ref) => txs = _Transactions(ref)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
        home: Consumer(builder: (context, ref, _) {
          ref.watch(transactionsProvider);
          return Scaffold(
            body: TextButton(
                onPressed: () => askAboutLeftover(context, month: '2026-12', minor: minor), child: const Text('open')),
          );
        }),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label));
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  // Lets the toast and its timers finish.
  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 4)).then((_) => tester.pumpAndSettle());

  testWidgets('Yes sends the full amount to the emergency fund as a transfer, once', (tester) async {
    await ask(tester, [bank, fund], textScale: 1.5);
    expect(find.text('Money left in your December budget'), findsOneWidget);
    expect(find.text('₹1,200.50'), findsOneWidget);
    await tap(tester, 'Yes');
    await tap(tester, 'Move money');
    expect(txs.transfers, [(from: 1, to: 2, amount: 1200.5, type: 'transfer')]);
    expect(find.text('Move money'), findsNothing);
    expect(await storage.read(key: 'budget_leftover_asked'), '2026-12 done');
    await drain(tester);
  });

  testWidgets('Other amount takes a part, but not more than is left over', (tester) async {
    await ask(tester, [bank, fund]);
    await tap(tester, 'Yes');
    await tap(tester, 'Other amount');
    await tester.enterText(find.byType(TextFormField), '1200.51');
    await tap(tester, 'Move money');
    expect(find.text('Only ₹1,200.50 is left over'), findsOneWidget);
    expect(txs.transfers, isEmpty);
    await tester.enterText(find.byType(TextFormField), '700');
    await tap(tester, 'Move money');
    expect(txs.transfers.single.amount, 700);
    await drain(tester);
  });

  testWidgets('an account without enough money is refused', (tester) async {
    await ask(tester, [bank, fund], minor: 900000);
    await tap(tester, 'Yes');
    await tap(tester, 'Move money');
    expect(find.textContaining('HDFC has only ₹5,000.00'), findsOneWidget);
    expect(txs.transfers, isEmpty);
  });

  testWidgets('with one account it says a second one is needed', (tester) async {
    await ask(tester, [bank]);
    await tap(tester, 'Yes');
    expect(find.textContaining('You need a second account'), findsOneWidget);
    expect(find.text('Open Accounts'), findsOneWidget);
    expect(await storage.read(key: 'budget_leftover_asked'), isNot('2026-12 done'));
  });

  testWidgets('No is remembered for the month; Not now is not', (tester) async {
    await ask(tester, [bank, fund]);
    await tap(tester, 'Not now');
    expect(await storage.read(key: 'budget_leftover_asked'), isNot('2026-12 done'));
    await tap(tester, 'open');
    await tap(tester, 'No');
    expect(await storage.read(key: 'budget_leftover_asked'), '2026-12 done');
    expect(txs.transfers, isEmpty);
  });
}
