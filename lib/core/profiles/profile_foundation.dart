import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../database/database.dart';

/// Deliberately off until all financial modules are scoped in Gate 1C-C/E.
const independentFinancialProfilesEnabled = false;

final _uuidPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

String newProfileUuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

void _validateUuid(String uuid) {
  if (!_uuidPattern.hasMatch(uuid)) throw ArgumentError.value(uuid, 'uuid');
}

enum ProfileLedgerState { migrationPending, empty, active }

class RegistryProfile {
  final String uuid;
  final int? legacyId;
  final String name;
  final String currency;
  final ProfileLedgerState ledgerState;

  const RegistryProfile(this.uuid, this.legacyId, this.name, this.currency, this.ledgerState);
}

/// Contains metadata only. The source ledger is never opened by this class.
class ProfileRegistry {
  static const schemaVersion = 1;
  final String root;
  Database? _database;

  ProfileRegistry(this.root);

  Future<Database> get _db async => _database ??= await openDatabase(
        p.join(root, 'profile_registry.db'),
        version: schemaVersion,
        onCreate: (db, _) async {
          await db.execute('''CREATE TABLE profiles (
            uuid TEXT PRIMARY KEY,
            legacy_id INTEGER UNIQUE,
            name TEXT NOT NULL,
            currency TEXT NOT NULL,
            ledger_state TEXT NOT NULL CHECK (ledger_state IN ('migrationPending','empty','active')),
            credential_state TEXT NOT NULL DEFAULT 'pending',
            created_at TEXT NOT NULL
          )''');
        },
      );

  Future<RegistryProfile> registerLegacy(int legacyId, String name, String currency) async {
    final db = await _db;
    final existing = await db.query('profiles', where: 'legacy_id = ?', whereArgs: [legacyId]);
    if (existing.isNotEmpty) return _fromRow(existing.single);
    final profile = RegistryProfile(newProfileUuid(), legacyId, name, currency, ProfileLedgerState.migrationPending);
    await db.insert('profiles', _toRow(profile), conflictAlgorithm: ConflictAlgorithm.ignore);
    final saved = await db.query('profiles', where: 'legacy_id = ?', whereArgs: [legacyId]);
    return _fromRow(saved.single);
  }

  Future<RegistryProfile> createEmpty(String name, String currency) async {
    if (name.trim().isEmpty || currency.trim().isEmpty) throw ArgumentError('Profile metadata required');
    final profile = RegistryProfile(newProfileUuid(), null, name.trim(), currency.trim(), ProfileLedgerState.empty);
    await (await _db).insert('profiles', _toRow(profile));
    return profile;
  }

  Future<RegistryProfile?> find(String uuid) async {
    _validateUuid(uuid);
    final rows = await (await _db).query('profiles', where: 'uuid = ?', whereArgs: [uuid]);
    return rows.isEmpty ? null : _fromRow(rows.single);
  }

  Future<void> markCredentialReady(String uuid) async {
    _validateUuid(uuid);
    final changed = await (await _db).update('profiles', {'credential_state': 'ready'},
        where: 'uuid = ?', whereArgs: [uuid]);
    if (changed != 1) throw StateError('Unknown profile');
  }

  Future<List<RegistryProfile>> list() async =>
      (await (await _db).query('profiles', orderBy: 'created_at, uuid')).map(_fromRow).toList();

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  Map<String, Object?> _toRow(RegistryProfile profile) => {
        'uuid': profile.uuid,
        'legacy_id': profile.legacyId,
        'name': profile.name,
        'currency': profile.currency,
        'ledger_state': profile.ledgerState.name,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      };

  RegistryProfile _fromRow(Map<String, Object?> row) => RegistryProfile(
        row['uuid'] as String,
        row['legacy_id'] as int?,
        row['name'] as String,
        row['currency'] as String,
        ProfileLedgerState.values.byName(row['ledger_state'] as String),
      );
}

/// A staged UUID-scoped secret is retained alongside the legacy credential.
/// The caller must first verify the old PIN. No legacy key is deleted here.
class ProfileCredentialTransition {
  final FlutterSecureStorage storage;
  final ProfileRegistry registry;

  ProfileCredentialTransition(this.storage, this.registry);

  String keyFor(String uuid) {
    _validateUuid(uuid);
    return 'profile-credential-v1-$uuid';
  }

  Future<void> stageAfterLegacyPin(
    String uuid,
    Future<bool> Function() verifyLegacyPin,
    String credentialEnvelope,
  ) async {
    final profile = await registry.find(uuid);
    if (profile?.legacyId == null || !await verifyLegacyPin()) {
      throw StateError('Legacy PIN verification required');
    }
    if (credentialEnvelope.isEmpty) throw ArgumentError('Empty credential envelope');
    final key = keyFor(uuid);
    await storage.write(key: key, value: credentialEnvelope);
    if (await storage.read(key: key) != credentialEnvelope) {
      throw StateError('Credential transition verification failed');
    }
    await registry.markCredentialReady(uuid);
  }
}

class AuthorizedProfileContext {
  final String uuid;
  final int generation;
  final DateTime expiresAt;
  final Object _capability;

  AuthorizedProfileContext._(this.uuid, this.generation, this.expiresAt, this._capability);
}

/// A successful PIN verifier is supplied by the caller. No financial DB is
/// opened for migration-pending identities or unauthenticated selection.
class ProfileSession {
  final ProfileRegistry registry;
  final Object _capability = Object();
  int _generation = 0;
  AuthorizedProfileContext? _active;
  String? _lastPinUuid;
  DateTime? _lastPinAt;

  ProfileSession(this.registry);

  AuthorizedProfileContext? get active => _active;

  bool isCurrent(AuthorizedProfileContext context) =>
      identical(context._capability, _capability) &&
      context.generation == _generation &&
      identical(_active, context) &&
      DateTime.now().isBefore(context.expiresAt);

  /// UI activity renews the five-minute idle window by issuing a new context.
  /// Existing work under the prior immutable context is revoked.
  AuthorizedProfileContext recordActivity(AuthorizedProfileContext context) {
    if (!isCurrent(context)) throw StateError('Profile session revoked');
    _generation++;
    return _active = AuthorizedProfileContext._(
      context.uuid, _generation, DateTime.now().add(const Duration(minutes: 5)), _capability,
    );
  }

  Future<AuthorizedProfileContext> unlockWithPin(
    String uuid,
    Future<bool> Function() verifyDestinationPin,
  ) async {
    lock();
    final requestGeneration = _generation;
    final profile = await registry.find(uuid);
    if (profile == null) throw StateError('Unknown profile');
    final verified = await verifyDestinationPin();
    if (requestGeneration != _generation || !verified) throw StateError('PIN authorization failed or revoked');
    if (profile.ledgerState == ProfileLedgerState.migrationPending) {
      _lastPinUuid = uuid;
      _lastPinAt = DateTime.now();
      throw StateError('Legacy financial data is migration pending');
    }
    _lastPinUuid = uuid;
    _lastPinAt = DateTime.now();
    return _active = AuthorizedProfileContext._(
      uuid, _generation, DateTime.now().add(const Duration(minutes: 5)), _capability,
    );
  }

  /// Biometric result may resume only the same recent PIN-bound session.
  Future<AuthorizedProfileContext> reunlockWithBiometric(
    String uuid,
    Future<bool> Function() authenticate,
  ) async {
    final generation = _generation;
    final pinAt = _lastPinAt;
    if (_lastPinUuid != uuid || pinAt == null ||
        DateTime.now().difference(pinAt) >= const Duration(minutes: 5)) {
      throw StateError('Destination PIN required');
    }
    final result = await authenticate();
    if (!result || generation != _generation || _lastPinUuid != uuid) {
      throw StateError('Biometric authorization failed or revoked');
    }
    final profile = await registry.find(uuid);
    if (generation != _generation || profile?.ledgerState == ProfileLedgerState.migrationPending || profile == null) {
      throw StateError('Profile unavailable');
    }
    return _active = AuthorizedProfileContext._(
      uuid, _generation, DateTime.now().add(const Duration(minutes: 5)), _capability,
    );
  }

  void lock({bool preserveBiometricBinding = false}) {
    _generation++;
    _active = null;
    if (!preserveBiometricBinding) {
      _lastPinUuid = null;
      _lastPinAt = null;
    }
  }

  void onBackground() => lock(preserveBiometricBinding: true);
}

class ProfileDatabaseManager {
  final String root;
  final ProfileRegistry registry;
  final ProfileSession session;

  ProfileDatabaseManager(this.root, this.registry, this.session);

  Future<T> withDatabase<T>(
    AuthorizedProfileContext context,
    Future<T> Function(DatabaseExecutor database) action,
  ) async {
    if (!session.isCurrent(context)) throw StateError('Profile session revoked');
    final profile = await registry.find(context.uuid);
    if (!session.isCurrent(context) || profile == null ||
        profile.ledgerState == ProfileLedgerState.migrationPending) {
      throw StateError('Profile session or ledger unavailable');
    }
    _validateUuid(context.uuid);
    final directory = Directory(p.join(root, 'profiles', context.uuid));
    await directory.create(recursive: true);
    if (!session.isCurrent(context)) throw StateError('Profile session revoked');
    final path = p.join(directory.path, 'finance.db');
    // The database handle is captured once. Never look up a mutable selection
    // after an await, and never fall back to money_manager.db.
    final db = await openDatabase(
      path,
      version: AppDatabase.schemaVersion,
      onCreate: AppDatabase.instance.createEmptyProfileSchema,
      onUpgrade: (_, __, ___) => throw StateError('Profile schema upgrade requires a reviewed migration'),
    );
    try {
      if (!session.isCurrent(context)) throw StateError('Profile session revoked');
      return await db.transaction((txn) async {
        final result = await action(txn);
        if (!session.isCurrent(context)) throw StateError('Profile session revoked during operation');
        return result;
      });
    } finally {
      await db.close();
    }
  }
}
