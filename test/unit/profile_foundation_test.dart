import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:money_manager/core/profiles/profile_foundation.dart';
import 'package:money_manager/core/profiles/profile_scope.dart';
import 'package:money_manager/core/profiles/migration_pending_view.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late Directory root;
  late ProfileRegistry registry;
  late ProfileSession session;
  late ProfileDatabaseManager manager;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('profile-foundation-');
    registry = ProfileRegistry(root.path);
    session = ProfileSession(registry);
    manager = ProfileDatabaseManager(root.path, registry, session);
  });

  tearDown(() async {
    await registry.close();
    await root.delete(recursive: true);
  });

  test('two profiles have distinct UUIDs and isolated overlapping local IDs', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    expect(a.uuid, isNot(b.uuid));
    final aContext = await session.unlockWithPin(a.uuid, () async => true);
    await manager.withDatabase(aContext, (db) async {
      final id = await db.insert('account', _account('A account'));
      expect(id, 1);
      await db.insert('transaction_log', _transaction(id, 1));
    });
    final bContext = await session.unlockWithPin(b.uuid, () async => true);
    await manager.withDatabase(bContext, (db) async {
      expect(await db.query('account'), isEmpty);
      expect(await db.query('transaction_log'), isEmpty);
      expect(await db.insert('account', _account('B account')), 1);
      expect(await db.insert('transaction_log', _transaction(1, 1)), 1);
      expect(await db.query('category'), isNotEmpty);
      await db.insert('category', {'name': 'B only', 'icon': 'category', 'color': '000000', 'type': 'expense'});
    });
    await expectLater(manager.withDatabase(aContext, (db) => db.query('account')), throwsStateError);
    final back = await session.unlockWithPin(a.uuid, () async => true);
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
    final context = await session.unlockWithPin(a.uuid, () async => true);
    final pin = Completer<bool>();
    final switchAttempt = session.unlockWithPin(b.uuid, () => pin.future);
    pin.complete(false);
    await expectLater(switchAttempt, throwsStateError);
    expect(session.isCurrent(context), isFalse);
    final fresh = await session.unlockWithPin(a.uuid, () async => true);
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
    final again = await session.unlockWithPin(a.uuid, () async => true);
    await manager.withDatabase(again, (db) async => expect(await db.query('account'), isEmpty));
  });

  test('legacy identity stays pending and never opens source ledger', () async {
    final legacyPath = p.join(root.path, 'money_manager.db');
    await File(legacyPath).writeAsString('protected legacy bytes');
    final first = await registry.registerLegacy(7, 'Legacy', 'USD');
    final second = await registry.registerLegacy(7, 'Renamed', 'USD');
    expect(first.uuid, second.uuid);
    await expectLater(session.unlockWithPin(first.uuid, () async => true), throwsStateError);
    expect(File(legacyPath).readAsString(), completion('protected legacy bytes'));
    expect(Directory(p.join(root.path, 'profiles', first.uuid)).exists(), completion(false));
  });

  test('biometric result cannot cross switch or survive process restart', () async {
    final a = await registry.createEmpty('A', 'USD');
    final b = await registry.createEmpty('B', 'USD');
    await session.unlockWithPin(a.uuid, () async => true);
    final biometric = Completer<bool>();
    final pending = session.reunlockWithBiometric(a.uuid, () => biometric.future);
    session.lock();
    biometric.complete(true);
    await expectLater(pending, throwsStateError);
    await expectLater(session.reunlockWithBiometric(b.uuid, () async => true), throwsStateError);
    await expectLater(ProfileSession(registry).reunlockWithBiometric(a.uuid, () async => true), throwsStateError);
  });

  test('failed database open does not fall back to legacy', () async {
    final a = await registry.createEmpty('A', 'USD');
    final context = await session.unlockWithPin(a.uuid, () async => true);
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
    final context = await session.unlockWithPin(profile.uuid, () async => true);
    expect(FinancialProfileScope(context: context, child: const SizedBox()), isNotNull);
  });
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
