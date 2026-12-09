import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/profiles/profile_bound_database.dart';
import 'package:money_manager/core/profiles/profile_foundation.dart';
import 'package:money_manager/core/profiles/profile_pin_authenticator.dart';
import 'package:money_manager/core/profiles/profile_scope.dart';
import 'package:money_manager/core/database/daos/account_dao.dart';
import 'package:money_manager/providers/accounts_provider.dart';
import 'package:money_manager/providers/budgets_provider.dart';
import 'package:money_manager/providers/categories_provider.dart';
import 'package:money_manager/providers/transactions_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Phase 5 scenario: two synthetic UUID profiles with different PINs and
/// distinct financial fixtures, read through the same provider graph the
/// internal financial screens use.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory root;
  late ProfileRegistry registry;
  late ProfileSession session;
  late ProfileDatabaseManager manager;
  late _MapPins pins;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('profile-scenario-');
    registry = ProfileRegistry(root.path);
    pins = _MapPins(registry);
    session = ProfileSession(registry, pins, _Biometrics());
    manager = ProfileDatabaseManager(root.path, registry, session);
  });

  tearDown(() async {
    await manager.close();
    await registry.close();
    await root.delete(recursive: true);
  });

  test('two profiles keep dashboard, ledger and budget data separate',
      () async {
    final personal = await registry.createEmpty('Personal A', 'INR');
    final business = await registry.createEmpty('Business B', 'INR');
    await pins.enroll(personal.uuid, '1379');
    await pins.enroll(business.uuid, '8642');
    expect(pins.pinOf(business.uuid), '8642');

    final month = DateTime.now().toIso8601String().substring(0, 7);
    final aContext = await session.unlockWithPin(personal.uuid, '1379');
    final aSource = ProfileBoundDatabaseSource(manager, session, aContext);
    await _seed(aSource, 'A Checking', 'A salary', 250000, month);
    final bContext = await session.unlockWithPin(business.uuid, '8642');
    final bSource = ProfileBoundDatabaseSource(manager, session, bContext);
    await _seed(bSource, 'B Checking', 'B invoice', 990000, month);
    expect(await _titles(bSource), ['B invoice']);

    final back = await session.unlockWithPin(personal.uuid, '1379');
    final backSource = ProfileBoundDatabaseSource(manager, session, back);
    final backContainer = ProviderContainer(overrides: [
      financialDatabaseSourceProvider.overrideWith((ref) => backSource),
      authorizedProfileContextProvider.overrideWithValue(back),
    ]);
    addTearDown(backContainer.dispose);
    await backContainer.read(accountsProvider.notifier).loadAccounts();
    await backContainer.read(transactionsProvider.notifier).loadTransactions();
    await backContainer.read(categoriesProvider.notifier).loadCategories();
    await backContainer.read(budgetsProvider.notifier).loadBudgetsForMonth(month);

    expect(backContainer.read(accountsProvider).accounts.single.name, 'A Checking');
    expect(backContainer.read(transactionsProvider).transactions.single.title,
        'A salary');
    expect(backContainer.read(transactionsProvider).transactions.single.amountMinorUnits,
        250000);
    expect(backContainer.read(budgetsProvider).budgets.single.limitAmountMinorUnits,
        150000);
    expect(backContainer.read(categoriesProvider).categories
        .where((category) => category.name == 'B only'), isEmpty);

    final other = await session.unlockWithPin(business.uuid, '8642');
    final otherSource = ProfileBoundDatabaseSource(manager, session, other);
    final otherContainer = ProviderContainer(overrides: [
      financialDatabaseSourceProvider.overrideWith((ref) => otherSource),
      authorizedProfileContextProvider.overrideWithValue(other),
    ]);
    addTearDown(otherContainer.dispose);
    await otherContainer.read(accountsProvider.notifier).loadAccounts();
    await otherContainer.read(transactionsProvider.notifier).loadTransactions();
    expect(otherContainer.read(accountsProvider).accounts.single.name, 'B Checking');
    expect(otherContainer.read(transactionsProvider).transactions.single.title,
        'B invoice');
    expect(otherContainer.read(transactionsProvider).transactions.single.amountMinorUnits,
        990000);

    // The revoked container keeps its last verified state but can no longer
    // publish a new load from the closed profile.
    session.lock();
    await expectLater(
        AccountDao(databaseSource: backSource).getAllAccounts(),
        throwsA(predicate(
            (error) => error.toString().contains('Profile session revoked'))));
    expect(backContainer.read(accountsProvider).accounts.single.name, 'A Checking');
  });

  test('wrong destination PIN never opens the other profile', () async {
    final personal = await registry.createEmpty('Personal A', 'INR');
    final business = await registry.createEmpty('Business B', 'INR');
    await pins.enroll(personal.uuid, '1379');
    await pins.enroll(business.uuid, '8642');
    await expectLater(
      session.unlockWithPin(business.uuid, '1379'),
      throwsA(isA<ProfileUnlockException>().having(
          (error) => error.reason, 'reason', ProfileUnlockFailure.invalidPin)),
    );
    final opened = await session.unlockWithPin(personal.uuid, '1379');
    final source = ProfileBoundDatabaseSource(manager, session, opened);
    expect(await _titles(source), isEmpty);
  });
}

Future<void> _seed(ProfileBoundDatabaseSource source, String accountName,
    String title, int amountMinor, String month) async {
  final db = await source.database;
  final accountId = await db.insert('account', {
    'name': accountName,
    'type': 'cash',
    'icon': 'wallet',
    'color': '000000',
    'created_at': DateTime.utc(2026, 12, 9).toIso8601String(),
  });
  await db.insert('transaction_log', {
    'account_id': accountId,
    'category_id': 1,
    'title': title,
    'amount': amountMinor / 100.0,
    'amount_minor': amountMinor,
    'type': 'income',
    'date': DateTime.utc(2026, 12, 9).toIso8601String(),
    'created_at': DateTime.utc(2026, 12, 9).toIso8601String(),
  });
  await db.insert('budget', {
    'category_id': 1,
    'month': month,
    'limit_amount': 1500.0,
    'limit_amount_minor': 150000,
  });
  await db.insert('category', {
    'name': '$accountName only',
    'icon': 'category',
    'color': '000000',
    'type': 'expense',
  });
}

Future<List<String>> _titles(ProfileBoundDatabaseSource source) async {
  final db = await source.database;
  final rows = await db.query('transaction_log', orderBy: 'id');
  return rows.map((row) => row['title'] as String).toList();
}

class _MapPins extends UuidProfilePinAuthenticator {
  _MapPins(ProfileRegistry registry) : super(registry, _UnusedSecrets());
  final _pins = <String, String>{};

  @override
  Future<void> enroll(String uuid, String pin) async {
    _pins[uuid] = pin;
  }

  String? pinOf(String uuid) => _pins[uuid];

  @override
  Future<bool> verifyDestinationPin(RegistryProfile profile, String pin) async =>
      _pins[profile.uuid] == pin;
}

class _UnusedSecrets implements ProfileSecretStore {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
}

class _Biometrics implements ProfileBiometricAuthenticator {
  @override
  Future<bool> authenticateSameProfile(String uuid) async => false;
}
