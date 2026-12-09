import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:money_manager/core/profiles/profile_foundation.dart';
import 'package:money_manager/core/profiles/profile_scope.dart';
import 'package:money_manager/core/profiles/migration_pending_view.dart';
import 'package:money_manager/core/profiles/profile_bound_database.dart';
import 'package:money_manager/core/profiles/profile_backup_service.dart';
import 'package:money_manager/core/profiles/profile_pin_authenticator.dart';
import 'package:money_manager/core/profiles/profile_internal_test_shell.dart';
import 'package:money_manager/core/database/daos/account_dao.dart';
import 'package:money_manager/core/database/daos/budget_dao.dart';
import 'package:money_manager/core/database/daos/category_dao.dart';
import 'package:money_manager/core/database/daos/transaction_dao.dart';
import 'package:money_manager/core/analytics/financial_snapshot_builder.dart';
import 'package:money_manager/models/account.dart';
import 'package:money_manager/models/budget.dart';
import 'package:money_manager/models/category.dart';
import 'package:money_manager/models/transaction.dart' as ledger;
import 'package:money_manager/providers/accounts_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late Directory root;
  late ProfileRegistry registry;
  late ProfileSession session;
  late ProfileDatabaseManager manager;
  late _FakePinAuthenticator pins;
  late _FakeBiometrics biometrics;
  late DateTime now;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('profile-foundation-');
    registry = ProfileRegistry(root.path);
    pins = _FakePinAuthenticator();
    biometrics = _FakeBiometrics();
    now = DateTime.utc(2026, 12, 8);
    session = ProfileSession(registry, pins, biometrics, clock: () => now);
    manager = ProfileDatabaseManager(root.path, registry, session);
  });

  tearDown(() async {
    await manager.close();
    await registry.close();
    await root.delete(recursive: true);
  });

  test('two profiles have distinct UUIDs and isolated overlapping local IDs', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    expect(a.uuid, isNot(b.uuid));
    final aContext = await session.unlockWithPin(a.uuid, '1234');
    await manager.withDatabase(aContext, (db) async {
      final id = await db.insert('account', _account('A account'));
      expect(id, 1);
      await db.insert('transaction_log', _transaction(id, 1));
    });
    final bContext = await session.unlockWithPin(b.uuid, '1234');
    await manager.withDatabase(bContext, (db) async {
      expect(await db.query('account'), isEmpty);
      expect(await db.query('transaction_log'), isEmpty);
      expect(await db.insert('account', _account('B account')), 1);
      expect(await db.insert('transaction_log', _transaction(1, 1)), 1);
      expect(await db.query('category'), isNotEmpty);
      await db.insert('category', {'name': 'B only', 'icon': 'category', 'color': '000000', 'type': 'expense'});
    });
    await expectLater(manager.withDatabase(aContext, (db) => db.query('account')), throwsStateError);
    final back = await session.unlockWithPin(a.uuid, '1234');
    await manager.withDatabase(back, (db) async {
      expect((await db.query('account')).single['name'], 'A account');
      expect(await db.query('transaction_log'), hasLength(1));
      expect(await db.query('category', where: 'name = ?', whereArgs: ['B only']), isEmpty);
      await expectLater(db.query('user_profile'), throwsA(isA<DatabaseException>()));
    });
  });

  test('destination PIN, revocation and in-flight rollback', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final context = await session.unlockWithPin(a.uuid, '1234');
    final pin = Completer<bool>();
    pins.nextVerification = pin.future;
    final switchAttempt = session.unlockWithPin(b.uuid, 'wrong');
    pin.complete(false);
    await expectLater(switchAttempt, throwsStateError);
    expect(session.isCurrent(context), isFalse);
    final fresh = await session.unlockWithPin(a.uuid, '1234');
    final started = Completer<void>();
    final proceed = Completer<void>();
    final pending = manager.withDatabase(fresh, (db) async {
      await db.insert('account', _account('rollback'));
      started.complete();
      await proceed.future;
    });
    await started.future;
    session.lock();
    proceed.complete();
    await expectLater(pending, throwsStateError);
    final again = await session.unlockWithPin(a.uuid, '1234');
    await manager.withDatabase(again, (db) async => expect(await db.query('account'), isEmpty));
  });

  test('legacy identity stays pending and never opens source ledger', () async {
    final legacyPath = p.join(root.path, 'money_manager.db');
    await File(legacyPath).writeAsString('protected legacy bytes');
    final first = await registry.registerLegacy(7, 'Legacy', 'USD');
    final second = await registry.registerLegacy(7, 'Renamed', 'USD');
    expect(first.uuid, second.uuid);
    await expectLater(session.unlockWithPin(first.uuid, '1234'), throwsStateError);
    expect(File(legacyPath).readAsString(), completion('protected legacy bytes'));
    expect(Directory(p.join(root.path, 'profiles', first.uuid)).exists(), completion(false));
  });

  test('biometric result cannot cross switch or survive process restart', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    await session.unlockWithPin(a.uuid, '1234');
    final biometric = Completer<bool>();
    biometrics.nextResult = biometric.future;
    final pending = session.reunlockWithBiometric(a.uuid);
    session.lock();
    biometric.complete(true);
    await expectLater(pending, throwsStateError);
    await expectLater(session.reunlockWithBiometric(b.uuid), throwsStateError);
    await expectLater(ProfileSession(registry, pins, biometrics, clock: () => now).reunlockWithBiometric(a.uuid), throwsStateError);
  });

  test('failed database open does not fall back to legacy', () async {
    final a = await registry.createEmpty('A', 'USD');
    final context = await session.unlockWithPin(a.uuid, '1234');
    final directory = Directory(p.join(root.path, 'profiles', a.uuid));
    await directory.create(recursive: true);
    await Directory(p.join(directory.path, 'finance.db')).create();
    await expectLater(manager.withDatabase(context, (db) => db.query('account')), throwsA(anything));
    expect(File(p.join(root.path, 'money_manager.db')).exists(), completion(false));
  });

  testWidgets('pending screen has no financial data and exposes recovery entry', (tester) async {
    var recovered = false;
    await tester.pumpWidget(MaterialApp(home: MigrationPendingView(
      profileName: 'Legacy', onRecovery: () => recovered = true,
    )));
    expect(find.textContaining('awaiting ownership confirmation'), findsOneWidget);
    expect(find.textContaining('balance'), findsNothing);
    await tester.tap(find.text('Recovery options'));
    expect(recovered, isTrue);
  });

  test('financial scope constructor accepts an authorized context', () async {
    final profile = await registry.createEmpty('A', 'USD');
    final context = await session.unlockWithPin(profile.uuid, '1234');
    expect(FinancialProfileScope(authorizedContext: context, manager: manager,
        session: session, child: const SizedBox()), isNotNull);
  });

  test('repeated activity during a long write keeps its lease and commits', () async {
    final profile = await registry.createEmpty('A', 'USD');
    final context = await session.unlockWithPin(profile.uuid, '1234');
    final started = Completer<void>();
    final resume = Completer<void>();
    final pending = manager.withWrite(context, (db) async {
      await db.insert('account', _account('long write'));
      started.complete();
      await resume.future;
    });
    await started.future;
    for (var i = 0; i < 4; i++) {
      now = now.add(const Duration(minutes: 4));
      expect(session.recordActivity(context), same(context));
    }
    resume.complete();
    await pending;
    expect(await manager.withRead(context, (db) => db.query('account')), hasLength(1));
  });

  test('repeated activity during long reads and stale result after switch', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final context = await session.unlockWithPin(a.uuid, '1234');
    final started = Completer<void>();
    final resume = Completer<void>();
    final pending = manager.withRead(context, (db) async {
      final rows = await db.query('account');
      started.complete();
      await resume.future;
      return rows;
    });
    await started.future;
    now = now.add(const Duration(minutes: 4));
    session.recordActivity(context);
    now = now.add(const Duration(minutes: 4));
    session.recordActivity(context);
    resume.complete();
    expect(await pending, isEmpty);
    final staleStarted = Completer<void>();
    final staleResume = Completer<void>();
    final stale = manager.withRead(context, (db) async {
      final rows = await db.query('account');
      staleStarted.complete();
      await staleResume.future;
      return rows;
    });
    await staleStarted.future;
    final switched = session.unlockWithPin(b.uuid, '1234');
    staleResume.complete();
    await expectLater(stale, throwsStateError);
    await switched;
  });

  test('idle expiry, explicit logout, background and process restart', () async {
    final profile = await registry.createEmpty('A', 'USD');
    var context = await session.unlockWithPin(profile.uuid, '1234');
    await manager.withRead(context, (db) => db.query('account'));
    expect(manager.openCount, 1);
    now = now.add(const Duration(minutes: 4));
    session.recordActivity(context);
    now = now.add(const Duration(minutes: 4));
    expect(session.isCurrent(context), isTrue);
    now = now.add(const Duration(minutes: 1));
    expect(session.isCurrent(context), isFalse);
    await expectLater(manager.withRead(context, (db) => db.query('account')), throwsStateError);
    context = await session.unlockWithPin(profile.uuid, '1234');
    await manager.withRead(context, (db) => db.query('account'));
    expect(manager.openCount, 2);
    session.onBackground();
    expect(session.isCurrent(context), isFalse);
    await session.reunlockWithBiometric(profile.uuid);
    session.logout();
    await expectLater(session.reunlockWithBiometric(profile.uuid), throwsStateError);
    await expectLater(ProfileSession(registry, pins, biometrics, clock: () => now)
        .reunlockWithBiometric(profile.uuid), throwsStateError);
  });

  test('single-flight opens, reuses connection and drains before switching', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final context = await session.unlockWithPin(a.uuid, '1234');
    await Future.wait(List.generate(8, (_) => manager.withRead(context, (db) => db.query('account'))));
    expect(manager.openCount, 1);
    final started = Completer<void>();
    final resume = Completer<void>();
    final write = manager.withWrite(context, (db) async {
      await db.insert('account', _account('rollback on switch'));
      started.complete();
      await resume.future;
    });
    await started.future;
    final bContext = await session.unlockWithPin(b.uuid, '1234');
    final bRead = manager.withRead(bContext, (db) => db.query('account'));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(manager.openCount, 1);
    resume.complete();
    await expectLater(write, throwsStateError);
    expect(await bRead, isEmpty);
    expect(manager.openCount, 2);
    await expectLater(manager.withRead(context, (db) => db.query('account')), throwsStateError);
  });

  test('concurrent writes use transactions and revoked state fails closed', () async {
    final profile = await registry.createEmpty('A', 'USD');
    final context = await session.unlockWithPin(profile.uuid, '1234');
    await Future.wait(List.generate(5, (i) => manager.withWrite(context,
        (db) => db.insert('account', _account('account $i')))));
    expect(await manager.withRead(context, (db) => db.query('account')), hasLength(5));
    await registry.revokeLedger(profile.uuid);
    await expectLater(manager.withRead(context, (db) => db.query('account')), throwsStateError);
    await expectLater(manager.withWrite(context, (db) => db.insert('account', _account('blocked'))), throwsStateError);
  });

  test('PIN failures and lockout cannot authorize a profile', () async {
    final profile = await registry.createEmpty('A', 'USD');
    for (var i = 0; i < 5; i++) {
      await expectLater(session.unlockWithPin(profile.uuid, 'wrong'), throwsStateError);
    }
    expect(pins.attempts, 5);
    await expectLater(session.unlockWithPin(profile.uuid, '1234'), throwsStateError);
    expect(session.active, isNull);
    await expectLater(manager.withRead(
      // No capability can be obtained under lockout.
      await ProfileSession(registry, _FakePinAuthenticator(), biometrics, clock: () => now)
          .unlockWithPin(profile.uuid, '1234'),
      (db) => db.query('account'),
    ), throwsStateError);
  });

  test('failed initialization recovers without opening legacy data', () async {
    final profile = await registry.createEmpty('A', 'USD');
    final context = await session.unlockWithPin(profile.uuid, '1234');
    final directory = Directory(p.join(root.path, 'profiles', profile.uuid));
    await directory.create(recursive: true);
    final blockedPath = Directory(p.join(directory.path, 'finance.db'));
    await blockedPath.create();
    await expectLater(manager.withRead(context, (db) => db.query('account')), throwsA(anything));
    expect(manager.openCount, 0);
    await blockedPath.delete();
    expect(await manager.withRead(context, (db) => db.query('account')), isEmpty);
    expect(manager.openCount, 1);
    expect(await File(p.join(root.path, 'money_manager.db')).exists(), isFalse);
  });

  test('background grace expires and credential change revokes biometric binding', () async {
    final profile = await registry.createEmpty('A', 'USD');
    await session.unlockWithPin(profile.uuid, '1234');
    session.onBackground();
    now = now.add(const Duration(minutes: 5));
    await expectLater(session.reunlockWithBiometric(profile.uuid), throwsStateError);
    await session.unlockWithPin(profile.uuid, '1234');
    session.onCredentialChanged();
    await expectLater(session.reunlockWithBiometric(profile.uuid), throwsStateError);
  });

  test('registry v1 upgrade preserves UUID mapping and accepts revoked state', () async {
    final uuid = newProfileUuid();
    final old = await openDatabase(p.join(root.path, 'profile_registry.db'), version: 1,
        onCreate: (db, _) => db.execute('''CREATE TABLE profiles (
          uuid TEXT PRIMARY KEY, legacy_id INTEGER UNIQUE, name TEXT NOT NULL,
          currency TEXT NOT NULL, ledger_state TEXT NOT NULL CHECK
          (ledger_state IN ('migrationPending','empty','active')),
          credential_state TEXT NOT NULL DEFAULT 'pending', created_at TEXT NOT NULL)'''));
    await old.insert('profiles', {
      'uuid': uuid, 'legacy_id': 42, 'name': 'Existing', 'currency': 'USD',
      'ledger_state': 'migrationPending', 'credential_state': 'pending',
      'created_at': '2026-12-08T00:00:00Z',
    });
    await old.close();
    final profile = await registry.find(uuid);
    expect(profile?.legacyId, 42);
    await registry.revokeLedger(uuid);
    expect((await registry.find(uuid))?.ledgerState, ProfileLedgerState.revoked);
  });

  test('credential staging requires real legacy PIN verifier result', () async {
    final profile = await registry.registerLegacy(9, 'Legacy', 'USD');
    final transition = ProfileCredentialTransition(
      const FlutterSecureStorage(), registry, pins);
    await expectLater(transition.stageAfterLegacyPin(profile.uuid, 'wrong', 'envelope'),
        throwsStateError);
    expect(pins.attempts, 1);
  });

  test('bound account DAO preserves overlapping IDs without cross-profile data', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final aContext = await session.unlockWithPin(a.uuid, '1234');
    final aDao = AccountDao(databaseSource: ProfileBoundDatabaseSource(manager, session, aContext));
    expect(await aDao.insertAccount(_modelAccount('A account')), 1);
    final bContext = await session.unlockWithPin(b.uuid, '1234');
    final bDao = AccountDao(databaseSource: ProfileBoundDatabaseSource(manager, session, bContext));
    expect(await bDao.getAllAccounts(), isEmpty);
    expect(await bDao.insertAccount(_modelAccount('B account')), 1);
    expect((await bDao.getAllAccounts()).single.name, 'B account');
    await expectLater(aDao.getAllAccounts(), throwsA(
      predicate((error) => error.toString().contains('Profile session revoked')),
    ));
  });

  test('bound DAOs isolate transactions, budgets and snapshots', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final aContext = await session.unlockWithPin(a.uuid, '1234');
    final aSource = ProfileBoundDatabaseSource(manager, session, aContext);
    final aAccounts = AccountDao(databaseSource: aSource);
    final aTransactions = TransactionDao(databaseSource: aSource);
    final aBudgets = BudgetDao(databaseSource: aSource);
    final aAccountId = await aAccounts.insertAccount(_modelAccount('A account'));
    final aTxId = await aTransactions.insertTransaction(_modelTransaction(aAccountId, 12.34));
    expect(aTxId, 1);
    await aBudgets.insertBudget(const Budget(categoryId: 1, month: '2026-12', limitAmount: 50));
    final aSnapshot = await FinancialSnapshotBuilder(databaseSource: aSource).build('2026-12');
    expect(aSnapshot.transactions, hasLength(1));
    expect(aSnapshot.budgets.single.limitAmountMinorUnits, 5000);

    final bContext = await session.unlockWithPin(b.uuid, '1234');
    final bSource = ProfileBoundDatabaseSource(manager, session, bContext);
    final bAccounts = AccountDao(databaseSource: bSource);
    final bTransactions = TransactionDao(databaseSource: bSource);
    final bBudgets = BudgetDao(databaseSource: bSource);
    expect(await bTransactions.getAllTransactions(), isEmpty);
    expect(await bBudgets.getBudgetsForMonth('2026-12'), isEmpty);
    expect(await CategoryDao(databaseSource: bSource).getAllCategories(), isNotEmpty);
    final bAccountId = await bAccounts.insertAccount(_modelAccount('B account'));
    expect(bAccountId, aAccountId);
    expect(await bTransactions.insertTransaction(_modelTransaction(bAccountId, 3.21)), aTxId);
    await bBudgets.insertBudget(const Budget(categoryId: 1, month: '2026-12', limitAmount: 7));
    final bSnapshot = await FinancialSnapshotBuilder(databaseSource: bSource).build('2026-12');
    expect(bSnapshot.transactions.single.amountMinorUnits, 321);
    expect(bSnapshot.budgets.single.limitAmountMinorUnits, 700);
    await expectLater(aTransactions.getAllTransactions(), throwsA(
      predicate((error) => error.toString().contains('Profile session revoked')),
    ));
  });

  test('scoped transfer balances reconcile in paise and stay in one file', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final context = await session.unlockWithPin(a.uuid, '1234');
    final source = ProfileBoundDatabaseSource(manager, session, context);
    final accounts = AccountDao(databaseSource: source);
    final transactions = TransactionDao(databaseSource: source);
    final from = await accounts.insertAccount(_modelAccount('from'));
    final to = await accounts.insertAccount(_modelAccount('to'));
    await transactions.insertTransaction(ledger.Transaction(
      accountId: from, transferToAccountId: to, categoryId: 1,
      title: 'Transfer', amount: 12.34, type: 'transfer',
      date: DateTime.utc(2026, 12, 8), isPrivate: false,
      createdAt: DateTime.utc(2026, 12, 8),
    ));
    expect((await accounts.getAccount(from))!.balanceMinorUnits, -1234);
    expect((await accounts.getAccount(to))!.balanceMinorUnits, 1234);
    expect((await accounts.getAllAccounts()).fold<int>(0,
        (sum, account) => sum + account.balanceMinorUnits), 0);
    final other = await session.unlockWithPin(b.uuid, '1234');
    final otherSource = ProfileBoundDatabaseSource(manager, session, other);
    expect(await TransactionDao(databaseSource: otherSource).getAllTransactions(), isEmpty);
  });

  test('personal and business fixtures reconcile with overlapping IDs',
      () async {
    final personal = await registry.createEmpty('Personal', 'INR');
    final business = await registry.createEmpty('Business', 'INR');

    Future<(int, int, int)> populate(
        String uuid, int opening, int income, int expense) async {
      final context = await session.unlockWithPin(uuid, '1234');
      final source = ProfileBoundDatabaseSource(manager, session, context);
      final accounts = AccountDao(databaseSource: source);
      final transactions = TransactionDao(databaseSource: source);
      final accountId = await accounts
          .insertAccount(_modelAccount(uuid).copyWith(balance: opening / 100));
      final incomeId = await transactions.insertTransaction(
          _modelTransaction(accountId, income / 100).copyWith(type: 'income'));
      await transactions
          .insertTransaction(_modelTransaction(accountId, expense / 100));
      final actual = (await accounts.getAccount(accountId))!.balanceMinorUnits;
      expect(actual - (opening + income - expense), 0);
      expect((await transactions.getAllTransactions()).length, 2);
      return (accountId, incomeId, actual);
    }

    final a = await populate(personal.uuid, 5000000, 1000000, 250000);
    final b = await populate(business.uuid, 10000000, 2500000, 800000);
    expect(a.$1, b.$1);
    expect(a.$2, b.$2);
    expect(a.$3, 5750000);
    expect(b.$3, 11700000);

    final personalAgain = await session.unlockWithPin(personal.uuid, '1234');
    final source = ProfileBoundDatabaseSource(manager, session, personalAgain);
    expect(
        (await AccountDao(databaseSource: source).getAccount(a.$1))!
            .balanceMinorUnits,
        5750000);
    expect(
        (await TransactionDao(databaseSource: source).getAllTransactions())
            .length,
        2);
  });

  test('encrypted backup restores only its confirmed UUID and preserves paise', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final context = await session.unlockWithPin(a.uuid, '1234');
    final source = ProfileBoundDatabaseSource(manager, session, context);
    final accountId = await AccountDao(databaseSource: source).insertAccount(_modelAccount('A'));
    await TransactionDao(databaseSource: source)
        .insertTransaction(_modelTransaction(accountId, 12.34));
    final backup = File(p.join(root.path, 'a-profile.mmbackup'));
    final service = ProfileBackupService(manager, session);
    await expectLater(service.createEncryptedBackup(context,
        File(p.join(root.path, 'profiles', b.uuid, 'unsafe.mmbackup')),
        'a-long-test-passphrase'), throwsArgumentError);
    await service.createEncryptedBackup(context, backup, 'a-long-test-passphrase');
    final envelope = await backup.readAsString();
    expect(envelope, isNot(contains('pin_hash')));
    expect(envelope, isNot(contains('A account')));
    final tampered = File(p.join(root.path, 'tampered.mmbackup'));
    final altered = jsonDecode(envelope) as Map<String, dynamic>;
    altered['uuid'] = b.uuid;
    await tampered.writeAsString(jsonEncode(altered));
    await expectLater(service.restoreEncryptedBackup(context, tampered,
        'a-long-test-passphrase', a.uuid), throwsFormatException);
    await expectLater(service.restoreEncryptedBackup(context, backup,
        'a-long-test-passphrase', b.uuid), throwsStateError);
    final saved = (await TransactionDao(databaseSource: source)
        .getAllTransactions()).single;
    await TransactionDao(databaseSource: source).deleteTransaction(saved);
    await service.restoreEncryptedBackup(context, backup,
        'a-long-test-passphrase', a.uuid);
    final reopened = await session.unlockWithPin(a.uuid, '1234');
    final restored = ProfileBoundDatabaseSource(manager, session, reopened);
    expect((await TransactionDao(databaseSource: restored)
        .getAllTransactions()).single.amountMinorUnits, 1234);
    expect((await AccountDao(databaseSource: restored)
        .getAccount(accountId))!.balanceMinorUnits, -1234);
    final other = await session.unlockWithPin(b.uuid, '1234');
    expect(await TransactionDao(databaseSource:
        ProfileBoundDatabaseSource(manager, session, other))
        .getAllTransactions(), isEmpty);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('interrupted profile file replacement recovers the original file', () async {
    final a = await registry.createEmpty('A', 'USD');
    final context = await session.unlockWithPin(a.uuid, '1234');
    final source = ProfileBoundDatabaseSource(manager, session, context);
    await AccountDao(databaseSource: source).insertAccount(_modelAccount('kept'));
    await expectLater(manager.withClosedProfileFile(context, (file) async {
      await file.rename('${file.path}.restore-rollback');
      throw StateError('Synthetic interruption');
    }), throwsStateError);
    await manager.withClosedProfileFile(context, (file) async {
      expect(await file.exists(), isTrue);
    });
    expect((await AccountDao(databaseSource: source)
        .getAllAccounts()).single.name, 'kept');
  });

  test('category archive and recurring posting stay in their profile', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final aContext = await session.unlockWithPin(a.uuid, '1234');
    final aSource = ProfileBoundDatabaseSource(manager, session, aContext);
    final aAccounts = AccountDao(databaseSource: aSource);
    final aCategories = CategoryDao(databaseSource: aSource);
    final aTransactions = TransactionDao(databaseSource: aSource);
    final accountId = await aAccounts.insertAccount(_modelAccount('A'));
    final categoryId = await aCategories.insertCategory(const Category(
      name: 'A custom', icon: 'tag', color: '000000',
      isDefault: false, type: 'expense',
    ));
    await aTransactions.insertTransaction(ledger.Transaction(
      accountId: accountId, categoryId: categoryId, title: 'Daily',
      amount: 1.23, type: 'expense', recurrence: 'daily',
      date: DateTime.utc(2026, 12, 1), isPrivate: false,
      createdAt: DateTime.utc(2026, 12, 1),
    ));
    expect(await aTransactions.postDueRecurrences(DateTime.utc(2026, 12, 3)),
        isTrue);
    expect(await aTransactions.postDueRecurrences(DateTime.utc(2026, 12, 3)),
        isFalse);
    final count = (await aTransactions.getAllTransactions()).length;
    expect(count, greaterThan(1));
    await aCategories.deleteCategory(categoryId, action: CategoryRemoval.archive);
    expect((await aCategories.getCategory(categoryId))!.isArchived, isTrue);
    expect((await aTransactions.getAllTransactions()).first.categoryId,
        categoryId);

    final bContext = await session.unlockWithPin(b.uuid, '1234');
    final bSource = ProfileBoundDatabaseSource(manager, session, bContext);
    final bCategories = CategoryDao(databaseSource: bSource);
    expect(await bCategories.insertCategory(const Category(
      name: 'B custom', icon: 'tag', color: '000000',
      isDefault: false, type: 'expense',
    )), categoryId);
    expect((await bCategories.getCategory(categoryId))!.isArchived, isFalse);
    expect(await TransactionDao(databaseSource: bSource).getAllTransactions(),
        isEmpty);
  });

  test('credit-card purchase and payment stay with overlapping account IDs', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final aContext = await session.unlockWithPin(a.uuid, '1234');
    final aSource = ProfileBoundDatabaseSource(manager, session, aContext);
    final aAccounts = AccountDao(databaseSource: aSource);
    final aTransactions = TransactionDao(databaseSource: aSource);
    final bankId = await aAccounts.insertAccount(_modelAccount('A bank'));
    final cardId = await aAccounts.insertAccount(_modelAccount('A card')
        .copyWith(type: 'Credit Card', limitAmount: 1000));
    await aTransactions.insertTransaction(ledger.Transaction(
      accountId: cardId, categoryId: 1, title: 'Purchase',
      amount: 20.01, type: 'expense', date: DateTime.utc(2026, 12, 8),
      isPrivate: false, createdAt: DateTime.utc(2026, 12, 8),
    ));
    await aTransactions.insertTransaction(ledger.Transaction(
      accountId: bankId, transferToAccountId: cardId, categoryId: 1,
      title: 'Payment', amount: 10, type: 'transfer',
      date: DateTime.utc(2026, 12, 8), isPrivate: false,
      createdAt: DateTime.utc(2026, 12, 8),
    ));
    expect((await aAccounts.getAccount(cardId))!.pendingPaymentMinorUnits, 1001);
    expect((await aAccounts.getAccount(bankId))!.balanceMinorUnits, -1000);

    final bContext = await session.unlockWithPin(b.uuid, '1234');
    final bSource = ProfileBoundDatabaseSource(manager, session, bContext);
    final bAccounts = AccountDao(databaseSource: bSource);
    expect(await bAccounts.insertAccount(_modelAccount('B bank')), bankId);
    expect(await bAccounts.insertAccount(_modelAccount('B card')
        .copyWith(type: 'Credit Card', limitAmount: 1000)), cardId);
    expect((await bAccounts.getAccount(cardId))!.pendingPaymentMinorUnits, 0);
    expect(await TransactionDao(databaseSource: bSource).getAllTransactions(),
        isEmpty);
  });

  test('scoped account provider never publishes an earlier profile balance', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final aContext = await session.unlockWithPin(a.uuid, '1234');
    final aSource = ProfileBoundDatabaseSource(manager, session, aContext);
    await AccountDao(databaseSource: aSource).insertAccount(_modelAccount('A account'));
    final aContainer = ProviderContainer(overrides: [
      financialDatabaseSourceProvider.overrideWith((ref) => aSource),
      authorizedProfileContextProvider.overrideWithValue(aContext),
    ]);
    addTearDown(aContainer.dispose);
    await aContainer.read(accountsProvider.notifier).loadAccounts();
    expect(aContainer.read(accountsProvider).accounts.single.name, 'A account');
    final bContext = await session.unlockWithPin(b.uuid, '1234');
    final bSource = ProfileBoundDatabaseSource(manager, session, bContext);
    final bContainer = ProviderContainer(overrides: [
      financialDatabaseSourceProvider.overrideWith((ref) => bSource),
      authorizedProfileContextProvider.overrideWithValue(bContext),
    ]);
    addTearDown(bContainer.dispose);
    await bContainer.read(accountsProvider.notifier).loadAccounts();
    expect(bContainer.read(accountsProvider).accounts, isEmpty);
    expect(aContainer.read(accountsProvider).accounts.single.name, 'A account');
  });

  test('UUID PIN enrollment, lockout and credential change are profile bound', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    final store = _MemorySecrets();
    final auth = UuidProfilePinAuthenticator(registry, store, clock: () => now);
    await auth.enroll(a.uuid, '1234');
    await auth.enroll(b.uuid, '5678');
    expect(await auth.verifyDestinationPin(a, '1234'), isTrue);
    expect(await auth.verifyDestinationPin(b, '1234'), isFalse);
    for (var i = 0; i < 5; i++) {
      expect(await auth.verifyDestinationPin(a, '0000'), isFalse);
    }
    expect(await auth.verifyDestinationPin(a, '1234'), isFalse);
    now = now.add(const Duration(minutes: 30));
    expect(await auth.verifyDestinationPin(a, '1234'), isTrue);
    await auth.changePin(a.uuid, '1234', '4321');
    expect(await auth.verifyDestinationPin(a, '1234'), isFalse);
    expect(await auth.verifyDestinationPin(a, '4321'), isTrue);
    expect(await auth.verifyDestinationPin(b, '5678'), isTrue);
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('failed UUID PIN rekey preserves previous credential', () async {
    final profile = await registry.createEmpty('A', 'USD');
    final store = _MemorySecrets();
    final auth = UuidProfilePinAuthenticator(registry, store, clock: () => now);
    await auth.enroll(profile.uuid, '1234');
    store.failKeySuffix = '-b';
    await expectLater(auth.changePin(profile.uuid, '1234', '5678'), throwsStateError);
    expect(await auth.verifyDestinationPin(profile, '1234'), isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('UUID credentials survive registry and session restart', () async {
    final a = await registry.createEmpty('Surya', 'INR');
    final b = await registry.createEmpty('Rama', 'INR');
    final secrets = _MemorySecrets();
    final enrolled = UuidProfilePinAuthenticator(registry, secrets,
        clock: () => now);
    await enrolled.enroll(a.uuid, '1234');
    await enrolled.enroll(b.uuid, '5678');
    await registry.close();

    final reopened = ProfileRegistry(root.path);
    final verifier = UuidProfilePinAuthenticator(reopened, secrets,
        clock: () => now);
    final restarted = ProfileSession(reopened, verifier, biometrics,
        clock: () => now);
    addTearDown(reopened.close);
    final aContext = await restarted.unlockWithPin(a.uuid, '1234');
    expect(restarted.isCurrent(aContext), isTrue);
    await expectLater(restarted.unlockWithPin(b.uuid, '1234'),
        throwsA(isA<ProfileUnlockException>().having(
          (error) => error.reason, 'reason', ProfileUnlockFailure.invalidPin)));
    final bContext = await restarted.unlockWithPin(b.uuid, '5678');
    expect(restarted.isCurrent(bContext), isTrue);
    expect(restarted.isCurrent(aContext), isFalse);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('internal profile shell hides financial state on idle expiry', (tester) async {
    final profile = RegistryProfile(newProfileUuid(), null, 'A', 'USD', ProfileLedgerState.empty);
    final uiRegistry = _FakeRegistry(root.path, profile);
    final uiSession = ProfileSession(uiRegistry, pins, biometrics, clock: () => now);
    final uiManager = ProfileDatabaseManager(root.path, uiRegistry, uiSession);
    final uuidPins = UuidProfilePinAuthenticator(uiRegistry, _MemorySecrets(), clock: () => now);
    await tester.pumpWidget(ProviderScope(child: ProfileInternalTestShell(
      registry: uiRegistry, session: uiSession, manager: uiManager, uuidPins: uuidPins,
      financialBody: const Text('Internal isolated financial summary'),
    )));
    await tester.pump();
    expect(find.text(profile.name), findsOneWidget);
    await tester.tap(find.text(profile.name));
    await tester.enterText(find.byKey(const Key('destination-pin-input')), '1234');
    await tester.tap(find.text('Unlock A'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Internal isolated financial summary'), findsOneWidget);
    expect(find.text('Partner Sharing'), findsNothing);
    expect(find.text('Backup'), findsNothing);
    expect(find.text('Monthly Reports'), findsNothing);
    now = now.add(const Duration(minutes: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Internal isolated financial summary'), findsNothing);
    expect(find.text('Destination PIN'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await uiManager.close();
      await uiRegistry.close();
    });
  });
}

class _FakeRegistry extends ProfileRegistry {
  final RegistryProfile profile;
  _FakeRegistry(super.root, this.profile);
  @override
  Future<List<RegistryProfile>> list() async => [profile];
  @override
  Future<RegistryProfile?> find(String uuid) async =>
      uuid == profile.uuid ? profile : null;
}

class _MemorySecrets implements ProfileSecretStore {
  final Map<String, String> values = {};
  String? failKeySuffix;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (failKeySuffix != null && key.endsWith(failKeySuffix!)) {
      failKeySuffix = null;
      throw StateError('Synthetic secure-storage failure');
    }
    values[key] = value;
  }
}

Account _modelAccount(String name) => Account(
    name: name, type: 'cash', balance: 0, icon: 'wallet', color: '000000',
    isShared: false, createdAt: DateTime.utc(2026, 12, 8));

ledger.Transaction _modelTransaction(int accountId, double amount) => ledger.Transaction(
    accountId: accountId, categoryId: 1, title: 'test', amount: amount,
    type: 'expense', date: DateTime.utc(2026, 12, 8), isPrivate: false,
    createdAt: DateTime.utc(2026, 12, 8));

class _FakePinAuthenticator implements ProfilePinAuthenticator {
  Future<bool>? nextVerification;
  int attempts = 0;
  DateTime? lockedUntil;

  @override
  Future<bool> verifyDestinationPin(RegistryProfile profile, String pin) async {
    final pending = nextVerification;
    nextVerification = null;
    if (pending != null) return pending;
    if (lockedUntil?.isAfter(DateTime.now()) == true) return false;
    if (pin == '1234') {
      attempts = 0;
      return true;
    }
    attempts++;
    if (attempts >= 5) lockedUntil = DateTime.now().add(const Duration(minutes: 30));
    return false;
  }
}

class _FakeBiometrics implements ProfileBiometricAuthenticator {
  Future<bool>? nextResult;
  @override
  Future<bool> authenticateSameProfile(String uuid) async {
    final pending = nextResult;
    nextResult = null;
    return pending ?? true;
  }
}

Map<String, Object?> _account(String name) => {
  'name': name, 'type': 'cash', 'icon': 'wallet', 'color': '000000',
  'created_at': DateTime.now().toIso8601String(),
};

Map<String, Object?> _transaction(int account, int category) => {
  'account_id': account, 'category_id': category, 'title': 'test', 'amount': 1.0,
  'amount_minor': 100, 'type': 'expense', 'date': '2026-12-08',
  'created_at': DateTime.now().toIso8601String(),
};
