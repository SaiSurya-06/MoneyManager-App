import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/models/account.dart';
import 'package:money_manager/pages/accounts/account_form.dart';
import 'package:money_manager/pages/transactions/transaction_form.dart';
import 'package:money_manager/providers/accounts_provider.dart';
import 'package:money_manager/providers/auth_provider.dart';
import 'package:money_manager/providers/categories_provider.dart';
import 'package:money_manager/providers/partner_sync_provider.dart';
import 'package:money_manager/providers/transactions_provider.dart';

import 'ledger_widget_support.dart';

/// #37: the "Share with partner" control reaches what is saved, and an edit keeps an older Private flag.
class RecordingAccounts extends TestAccounts {
  RecordingAccounts(super.accounts);

  final addedShared = <bool>[];
  final updated = <Account>[];

  @override
  Future<int?> addAccount(
    String name,
    String type,
    double balance,
    String icon,
    String color,
    bool isShared, [
    double? limitAmount,
    int? billingCycleStartDay,
    int? statementDueDay,
    double? minimumDue,
    String? billingConfiguration,
  ]) async {
    addedShared.add(isShared);
    return 99;
  }

  @override
  Future<bool> updateAccount(Account account,
      {bool updateBalance = false, Account? billingPrevious}) async {
    updated.add(account);
    return true;
  }
}

class _Partner extends PartnerSyncNotifier {
  _Partner(super.ref);
  void connect() => state = state.copyWith(isConnected: true, roomCode: 'Ab12Cd', partnerName: 'UAT_Partner');
}

void main() {
  late _Partner partner;
  late RecordingAccounts accounts;
  late TestTransactions txs;

  // Already answered "Share" for this partner, unless a test says otherwise.
  setUp(() => FlutterSecureStorage.setMockInitialValues({'partner_share_default': 'share:Ab12Cd'}));

  Future<void> open(WidgetTester tester, Widget form) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 2600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    accounts = RecordingAccounts([testBank()]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        accountsProvider.overrideWith((_) => accounts),
        categoriesProvider.overrideWith((ref) => TestCategories(ref, [testFood])),
        authProvider.overrideWith((_) => TestAuth()),
        partnerSyncProvider.overrideWith((ref) => partner = _Partner(ref)),
        transactionsProvider.overrideWith((ref) => txs = TestTransactions(ref, [])),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute<void>(builder: (_) => Scaffold(body: form))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final container =
        ProviderScope.containerOf(tester.element(find.byType(form.runtimeType)));
    container.read(transactionsProvider);
    container.read(accountsProvider);
    container.read(partnerSyncProvider);
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  // Lets the toast and its timers finish.
  Future<void> drain(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 4)).then((_) => tester.pumpAndSettle());

  final sharedSwitch = find.byKey(const Key('account-shared-switch'));

  testWidgets('the Private option is gone, and editing an older private transaction keeps it unsent',
      (tester) async {
    await open(tester,
        TransactionForm(transaction: testExpense(5, 'UAT_Gift').copyWith(isPrivate: true)));
    expect(find.text('Private'), findsNothing);
    await tap(tester, find.text('Save Changes').last);
    expect(txs.updated.single.isPrivate, isTrue);
    await drain(tester);
  });

  Future<void> fillNewAccount(WidgetTester tester) async {
    await tester.enterText(find.byType(TextFormField).at(0), 'UAT_New');
    await tester.enterText(find.byType(TextFormField).at(1), '1500');
    await tester.pump();
  }

  testWidgets('without a partner a new account is not shared unless switched on', (tester) async {
    await open(tester, const AccountForm());
    await fillNewAccount(tester);
    await tap(tester, find.text('Create Account').last);
    expect(accounts.addedShared, [false]);
    await drain(tester);
  });

  testWidgets('a new account switched on is shared', (tester) async {
    await open(tester, const AccountForm());
    await fillNewAccount(tester);
    await tap(tester, sharedSwitch);
    await tap(tester, find.text('Create Account').last);
    expect(accounts.addedShared, [true]);
    await drain(tester);
  });

  testWidgets('with a partner connected a new account is shared, also when the connection loads late',
      (tester) async {
    await open(tester, const AccountForm());
    await fillNewAccount(tester);
    partner.connect();
    await tester.pump();
    expect(tester.widget<SwitchListTile>(sharedSwitch).value, isTrue);
    await tap(tester, find.text('Create Account').last);
    expect(accounts.addedShared, [true]);
    await drain(tester);
  });

  for (final (answer, saved, kept) in [
    ('Share', [true], 'share:Ab12Cd'),
    ('Keep private', [false], 'private:Ab12Cd'),
    (null, <bool>[], 'private:another partner'),
  ]) {
    testWidgets('the first account shared by default is asked about (answer: $answer)', (tester) async {
      FlutterSecureStorage.setMockInitialValues({'partner_share_default': 'private:another partner'});
      await open(tester, const AccountForm());
      await fillNewAccount(tester);
      partner.connect();
      await tester.pump();
      await tap(tester, find.text('Create Account').last);
      await tester.pumpAndSettle();
      expect(find.text('Share this account?'), findsOneWidget);
      expect(accounts.addedShared, isEmpty);
      if (answer == null) {
        await tester.tapAt(const Offset(5, 5)); // outside the question
      } else {
        await tester.tap(find.text(answer));
      }
      await tester.pumpAndSettle();
      expect(accounts.addedShared, saved);
      expect(await const FlutterSecureStorage().read(key: 'partner_share_default'), kept);
      await drain(tester);
    });
  }

  for (final shareThisOne in [false, true]) {
    testWidgets('after "Keep private" later accounts start private (this one switched on: $shareThisOne)',
        (tester) async {
      FlutterSecureStorage.setMockInitialValues({'partner_share_default': 'private:Ab12Cd'});
      await open(tester, const AccountForm());
      await fillNewAccount(tester);
      partner.connect();
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(sharedSwitch).value, isFalse);
      if (shareThisOne) await tap(tester, sharedSwitch);
      await tap(tester, find.text('Create Account').last);
      expect(find.text('Share this account?'), findsNothing);
      expect(accounts.addedShared, [shareThisOne]);
      await drain(tester);
    });
  }

  testWidgets('after "Keep private" an account added from the transaction form starts private',
      (tester) async {
    FlutterSecureStorage.setMockInitialValues({'partner_share_default': 'private:Ab12Cd'});
    await open(tester, const TransactionForm());
    partner.connect();
    await tap(tester, find.byTooltip('Quick Add Account'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Account Name'), 'UAT_Quick');
    expect(tester.widget<SwitchListTile>(find.byKey(const Key('quick-account-shared-switch'))).value, isFalse);
    await tap(tester, find.text('Add').last);
    expect(accounts.addedShared, [false]);
    await drain(tester);
  });

  testWidgets('with a partner connected a new account can still be kept private', (tester) async {
    await open(tester, const AccountForm());
    await fillNewAccount(tester);
    partner.connect();
    await tester.pump();
    await tap(tester, sharedSwitch);
    await tap(tester, find.text('Create Account').last);
    expect(accounts.addedShared, [false]);
    await drain(tester);
  });

  testWidgets('with a partner connected an existing private account stays private', (tester) async {
    await open(tester, AccountForm(account: testBank().copyWith(isShared: false)));
    partner.connect();
    await tester.pump();
    await tap(tester, find.text('Save Changes').last);
    expect(accounts.updated.single.isShared, isFalse);
    await drain(tester);
  });

  for (final keepPrivate in [false, true]) {
    testWidgets('an account added from the transaction form follows its switch (kept private: $keepPrivate)',
        (tester) async {
      await open(tester, const TransactionForm());
      partner.connect();
      await tap(tester, find.byTooltip('Quick Add Account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Account Name'), 'UAT_Quick');
      final quickSwitch = find.byKey(const Key('quick-account-shared-switch'));
      expect(tester.widget<SwitchListTile>(quickSwitch).value, isTrue);
      if (keepPrivate) await tap(tester, quickSwitch);
      await tap(tester, find.text('Add').last);
      expect(accounts.addedShared, [!keepPrivate]);
      await drain(tester);
    });
  }

  testWidgets('sharing can be switched off for an existing account', (tester) async {
    await open(tester, AccountForm(account: testBank().copyWith(isShared: true)));
    await tap(tester, sharedSwitch);
    await tap(tester, find.text('Save Changes').last);
    expect(accounts.updated.single.isShared, isFalse);
    await drain(tester);
  });
}
