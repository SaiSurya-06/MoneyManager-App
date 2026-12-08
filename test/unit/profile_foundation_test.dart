import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:money_manager/core/profiles/profile_foundation.dart';
import 'package:money_manager/core/profiles/profile_scope.dart';
import 'package:money_manager/core/profiles/migration_pending_view.dart';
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
    expect(FinancialProfileScope(authorizedContext: context, child: const SizedBox()), isNotNull);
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
    await registry.setLedgerState(profile.uuid, ProfileLedgerState.revoked);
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
    await registry.setLedgerState(uuid, ProfileLedgerState.revoked);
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
}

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
