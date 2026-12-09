import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import '../../providers/auth_provider.dart';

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

enum ProfileLedgerState { migrationPending, empty, active, revoked }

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
  static const schemaVersion = 2;
  final String root;
  Database? _database;
  Future<Database>? _opening;

  ProfileRegistry(this.root);

  Future<Database> get _db => _database != null
      ? Future.value(_database)
      : _opening ??= _open();

  Future<Database> _open() async {
    try {
      return _database = await openDatabase(
        p.join(root, 'profile_registry.db'),
        version: schemaVersion,
        onCreate: (db, _) => _createTable(db),
        onUpgrade: (db, oldVersion, _) async {
          if (oldVersion != 1) throw StateError('Unsupported registry migration');
          await db.execute('ALTER TABLE profiles RENAME TO profiles_v1');
          await _createTable(db);
          await db.execute('''INSERT INTO profiles
            (uuid, legacy_id, name, currency, ledger_state, credential_state, created_at)
            SELECT uuid, legacy_id, name, currency, ledger_state, credential_state, created_at
            FROM profiles_v1''');
          await db.execute('DROP TABLE profiles_v1');
        },
      );
    } finally {
      _opening = null;
    }
  }

  Future<void> _createTable(Database db) async {
          await db.execute('''CREATE TABLE profiles (
            uuid TEXT PRIMARY KEY,
            legacy_id INTEGER UNIQUE,
            name TEXT NOT NULL,
            currency TEXT NOT NULL,
            ledger_state TEXT NOT NULL CHECK (ledger_state IN ('migrationPending','empty','active','revoked')),
            credential_state TEXT NOT NULL DEFAULT 'pending',
            created_at TEXT NOT NULL
          )''');
  }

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

  /// Updates the visible metadata of an existing profile. Financial rows and
  /// credentials are untouched.
  Future<void> updateMetadata(String uuid,
      {required String name, required String currency}) async {
    _validateUuid(uuid);
    final cleaned = name.trim();
    if (cleaned.isEmpty) throw ArgumentError('Profile name required');
    final changed = await (await _db).update(
        'profiles', {'name': cleaned, 'currency': currency.trim()},
        where: 'uuid = ?', whereArgs: [uuid]);
    if (changed != 1) throw StateError('Unknown profile');
  }

  Future<void> markCredentialReady(String uuid) async {
    _validateUuid(uuid);
    final changed = await (await _db).update('profiles', {'credential_state': 'ready'},
        where: 'uuid = ?', whereArgs: [uuid]);
    if (changed != 1) throw StateError('Unknown profile');
  }

  /// Gate B permits revocation only. Migration activation needs a later gate.
  Future<void> revokeLedger(String uuid) async {
    _validateUuid(uuid);
    final changed = await (await _db).update('profiles', {'ledger_state': ProfileLedgerState.revoked.name},
        where: 'uuid = ?', whereArgs: [uuid]);
    if (changed != 1) throw StateError('Unknown profile');
  }

  Future<List<RegistryProfile>> list() async =>
      (await (await _db).query('profiles', orderBy: 'created_at, uuid')).map(_fromRow).toList();

  Future<void> close() async {
    if (_opening != null) await _opening;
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
  final ProfilePinAuthenticator authenticator;

  ProfileCredentialTransition(this.storage, this.registry, this.authenticator);

  String keyFor(String uuid) {
    _validateUuid(uuid);
    return 'profile-credential-v1-$uuid';
  }

  Future<void> stageAfterLegacyPin(
    String uuid,
    String legacyPin,
    String credentialEnvelope,
  ) async {
    final profile = await registry.find(uuid);
    if (profile == null || profile.legacyId == null ||
        !await authenticator.verifyDestinationPin(profile, legacyPin)) {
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
  final Object _capability;

  AuthorizedProfileContext._(this.uuid, this.generation, this._capability);
}

abstract class ProfilePinAuthenticator {
  Future<bool> verifyDestinationPin(RegistryProfile profile, String pin);
}

enum ProfileUnlockFailure { invalidPin, interrupted, unavailable }

class ProfileUnlockException extends StateError {
  final ProfileUnlockFailure reason;
  ProfileUnlockException(this.reason) : super(reason.name);
}

abstract class ProfileBiometricAuthenticator {
  Future<bool> authenticateSameProfile(String uuid);
}

class DeviceProfileBiometricAuthenticator implements ProfileBiometricAuthenticator {
  final LocalAuthentication device;
  DeviceProfileBiometricAuthenticator(this.device);

  @override
  Future<bool> authenticateSameProfile(String uuid) => device.authenticate(
        localizedReason: 'Re-unlock your Money Manager profile',
        options: const AuthenticationOptions(stickyAuth: true, biometricOnly: true),
      );
}

/// Adapter to the existing production PIN verifier and its lockout rules.
/// New empty profiles require a UUID credential enrollment integration before
/// this adapter can authorize them; it fails closed for those identities.
class LegacyProfilePinAuthenticator implements ProfilePinAuthenticator {
  final AuthNotifier auth;
  LegacyProfilePinAuthenticator(this.auth);

  @override
  Future<bool> verifyDestinationPin(RegistryProfile profile, String pin) async {
    final legacyId = profile.legacyId;
    if (legacyId == null) throw StateError('UUID PIN enrollment not integrated');
    final matches = auth.currentState.profiles.where((entry) => entry.id == legacyId);
    if (matches.length != 1) throw StateError('Legacy identity unavailable');
    auth.selectProfile(matches.single);
    final verified = await auth.verifyPin(pin);
    return verified && auth.currentState.status == AuthStatus.authenticated &&
        auth.currentState.profile?.id == legacyId;
  }
}

typedef ProfileClock = DateTime Function();

/// Session generation changes only on a security boundary, not ordinary use.
class ProfileSession {
  final ProfileRegistry registry;
  final ProfilePinAuthenticator authenticator;
  final ProfileBiometricAuthenticator biometrics;
  final ProfileClock clock;
  final Object _capability = Object();
  final List<void Function()> _revocationListeners = [];
  int _generation = 0;
  AuthorizedProfileContext? _active;
  String? _lastPinUuid;
  DateTime? _lastPinAt;
  DateTime? _idleDeadline;

  ProfileSession(this.registry, this.authenticator, this.biometrics, {ProfileClock? clock})
      : clock = clock ?? DateTime.now;

  AuthorizedProfileContext? get active => _active;

  void addRevocationListener(void Function() listener) => _revocationListeners.add(listener);

  bool isCurrent(AuthorizedProfileContext context) {
    final deadline = _idleDeadline;
    if (deadline != null && !clock().isBefore(deadline) && _active != null) {
      lock();
      return false;
    }
    return identical(context._capability, _capability) &&
        context.generation == _generation &&
        identical(_active, context) && deadline != null;
  }

  /// Activity renews the same capability. In-flight work keeps its lease.
  AuthorizedProfileContext recordActivity(AuthorizedProfileContext context) {
    if (!isCurrent(context)) throw StateError('Profile session revoked');
    _idleDeadline = clock().add(const Duration(minutes: 5));
    return context;
  }

  Future<AuthorizedProfileContext> unlockWithPin(String uuid, String pin) async {
    logout();
    final requestGeneration = _generation;
    final profile = await registry.find(uuid);
    if (profile == null) throw StateError('Unknown profile');
    final verified = await authenticator.verifyDestinationPin(profile, pin);
    if (requestGeneration != _generation) {
      throw ProfileUnlockException(ProfileUnlockFailure.interrupted);
    }
    if (!verified) throw ProfileUnlockException(ProfileUnlockFailure.invalidPin);
    final latest = await registry.find(uuid);
    if (requestGeneration != _generation || latest == null) {
      throw ProfileUnlockException(ProfileUnlockFailure.interrupted);
    }
    if (latest.ledgerState == ProfileLedgerState.migrationPending) {
      _lastPinUuid = uuid;
      _lastPinAt = clock();
      throw StateError('Legacy financial data is migration pending');
    }
    if (!_allowed(latest.ledgerState)) {
      throw ProfileUnlockException(ProfileUnlockFailure.unavailable);
    }
    _lastPinUuid = uuid;
    _lastPinAt = clock();
    _idleDeadline = clock().add(const Duration(minutes: 5));
    return _active = AuthorizedProfileContext._(uuid, _generation, _capability);
  }

  /// Biometric result may resume only the same recent PIN-bound session.
  Future<AuthorizedProfileContext> reunlockWithBiometric(String uuid) async {
    final generation = _generation;
    final pinAt = _lastPinAt;
    if (_lastPinUuid != uuid || pinAt == null ||
        clock().difference(pinAt) >= const Duration(minutes: 5)) {
      throw StateError('Destination PIN required');
    }
    final result = await biometrics.authenticateSameProfile(uuid);
    if (!result || generation != _generation || _lastPinUuid != uuid) {
      throw StateError('Biometric authorization failed or revoked');
    }
    final profile = await registry.find(uuid);
    if (generation != _generation || profile == null || !_allowed(profile.ledgerState)) {
      throw StateError('Profile unavailable');
    }
    _idleDeadline = clock().add(const Duration(minutes: 5));
    return _active = AuthorizedProfileContext._(uuid, _generation, _capability);
  }

  void lock({bool preserveBiometricBinding = false}) {
    _generation++;
    _active = null;
    _idleDeadline = null;
    if (!preserveBiometricBinding) {
      _lastPinUuid = null;
      _lastPinAt = null;
    }
    for (final listener in List<void Function()>.of(_revocationListeners)) {
      listener();
    }
  }

  void onBackground() => lock(preserveBiometricBinding: true);
  void logout() => lock();
  void onCredentialChanged() => lock();

  bool _allowed(ProfileLedgerState state) =>
      state == ProfileLedgerState.empty || state == ProfileLedgerState.active;
}

class ProfileDatabaseManager {
  final String root;
  final ProfileRegistry registry;
  final ProfileSession session;
  _ProfileConnection? _connection;
  Future<void> _serial = Future.value();
  int openCount = 0;

  ProfileDatabaseManager(this.root, this.registry, this.session) {
    session.addRevocationListener(() => unawaited(close()));
  }

  Future<T> _exclusive<T>(Future<T> Function() action) async {
    final previous = _serial;
    final done = Completer<void>();
    _serial = done.future;
    await previous;
    try {
      return await action();
    } finally {
      done.complete();
    }
  }

  Future<_ProfileConnection> _lease(AuthorizedProfileContext context) async {
    if (!session.isCurrent(context)) throw StateError('Profile session revoked');
    final profile = await registry.find(context.uuid);
    if (!session.isCurrent(context) || profile == null ||
        (profile.ledgerState != ProfileLedgerState.empty &&
            profile.ledgerState != ProfileLedgerState.active)) {
      throw StateError('Profile session or ledger unavailable');
    }
    return _exclusive(() async {
      if (!session.isCurrent(context)) throw StateError('Profile session revoked');
      final latest = await registry.find(context.uuid);
      if (latest == null ||
          (latest.ledgerState != ProfileLedgerState.empty &&
              latest.ledgerState != ProfileLedgerState.active) ||
          !session.isCurrent(context)) {
        throw StateError('Profile ledger unavailable');
      }
      if (_connection != null && _connection!.uuid != context.uuid) {
        await _closeConnection();
      }
      if (_connection == null) {
        _validateUuid(context.uuid);
        final directory = Directory(p.join(root, 'profiles', context.uuid));
        await directory.create(recursive: true);
        if (!session.isCurrent(context)) throw StateError('Profile session revoked');
        final path = p.join(directory.path, 'finance.db');
        // Failure does not install a connection or consult the legacy ledger.
        final db = await openDatabase(
          path,
          version: AppDatabase.schemaVersion,
          onCreate: AppDatabase.instance.createEmptyProfileSchema,
          onUpgrade: (_, __, ___) =>
              throw StateError('Profile schema upgrade requires a reviewed migration'),
        );
        if (!session.isCurrent(context)) {
          await db.close();
          throw StateError('Profile session revoked during open');
        }
        final afterOpen = await registry.find(context.uuid);
        if (afterOpen == null ||
            (afterOpen.ledgerState != ProfileLedgerState.empty &&
                afterOpen.ledgerState != ProfileLedgerState.active) ||
            !session.isCurrent(context)) {
          await db.close();
          throw StateError('Profile ledger unavailable after open');
        }
        _connection = _ProfileConnection(context.uuid, db);
        openCount++;
      }
      final connection = _connection!;
      connection.leases++;
      return connection;
    });
  }

  Future<void> _release(_ProfileConnection connection) async {
    connection.leases--;
    if (connection.leases == 0) connection.drained?.complete();
  }

  Future<void> _closeConnection() async {
    final connection = _connection;
    if (connection == null) return;
    if (connection.leases > 0) {
      connection.drained ??= Completer<void>();
      await connection.drained!.future;
    }
    await connection.db.close();
    if (identical(_connection, connection)) _connection = null;
  }

  Future<void> close() => _exclusive(_closeConnection);

  /// Serializes file-level maintenance against lease acquisition. The caller
  /// must recheck authorization after any asynchronous file operation.
  Future<T> withClosedProfileFile<T>(AuthorizedProfileContext context,
      Future<T> Function(File file) action) => _exclusive(() async {
    if (!await _authorized(context)) throw StateError('Profile session revoked');
    await _closeConnection();
    if (!await _authorized(context)) throw StateError('Profile session revoked');
    final file = File(p.join(root, 'profiles', context.uuid, 'finance.db'));
    final rollback = File('${file.path}.restore-rollback');
    if (!await file.exists() && await rollback.exists()) {
      await rollback.rename(file.path);
    }
    if (await file.exists() && await rollback.exists()) {
      var valid = false;
      Database? candidate;
      try {
        candidate = await openDatabase(file.path, readOnly: true,
            singleInstance: false);
        final check = await candidate.rawQuery('PRAGMA integrity_check');
        valid = check.length == 1 && check.single.values.single == 'ok' &&
            await candidate.getVersion() == AppDatabase.schemaVersion;
      } catch (_) {
        valid = false;
      } finally {
        await candidate?.close();
      }
      if (valid) {
        await rollback.delete();
      } else {
        await file.delete();
        await rollback.rename(file.path);
      }
    }
    if (!await file.exists()) throw StateError('Profile database unavailable');
    final result = await action(file);
    if (!await _authorized(context)) throw StateError('Profile session revoked');
    return result;
  });

  Future<bool> _authorized(AuthorizedProfileContext context) async {
    if (!session.isCurrent(context)) return false;
    final profile = await registry.find(context.uuid);
    return session.isCurrent(context) && profile != null &&
        (profile.ledgerState == ProfileLedgerState.empty ||
            profile.ledgerState == ProfileLedgerState.active);
  }

  /// Reads are not wrapped in a write transaction; stale results are rejected.
  Future<T> withRead<T>(
    AuthorizedProfileContext context,
    Future<T> Function(ProfileReadLease database) action,
  ) async {
    final connection = await _lease(context);
    try {
      final result = await action(ProfileReadLease._(connection.db, session, context));
      if (!await _authorized(context)) throw StateError('Stale profile result');
      return result;
    } finally {
      await _release(connection);
    }
  }

  /// A revoked lease rolls back its transaction before the switch can close.
  Future<T> withWrite<T>(
    AuthorizedProfileContext context,
    Future<T> Function(DatabaseExecutor database) action,
  ) async {
    final connection = await _lease(context);
    try {
      if (!session.isCurrent(context)) throw StateError('Profile session revoked');
      return await connection.db.transaction((txn) async {
        final result = await action(txn);
        if (!await _authorized(context)) throw StateError('Profile session or ledger revoked during operation');
        return result;
      });
    } finally {
      await _release(connection);
    }
  }

  /// Compatibility for the gated foundation; callers should choose read/write.
  Future<T> withDatabase<T>(
    AuthorizedProfileContext context,
    Future<T> Function(DatabaseExecutor database) action,
  ) => withWrite(context, action);
}

/// Intentionally exposes no insert/update/delete/execute surface.
class ProfileReadLease {
  final Database _db;
  final ProfileSession _session;
  final AuthorizedProfileContext _context;
  ProfileReadLease._(this._db, this._session, this._context);

  Future<List<Map<String, Object?>>> query(String table,
      {bool? distinct, List<String>? columns, String? where,
      List<Object?>? whereArgs, String? groupBy, String? having,
      String? orderBy, int? limit, int? offset}) async {
    if (!_session.isCurrent(_context)) throw StateError('Read lease revoked');
    final result = await _db.query(table, distinct: distinct, columns: columns,
        where: where, whereArgs: whereArgs, groupBy: groupBy, having: having,
        orderBy: orderBy, limit: limit, offset: offset);
    if (!_session.isCurrent(_context)) throw StateError('Stale profile result');
    return result;
  }

  Future<List<Map<String, Object?>>> rawQuery(String sql,
      [List<Object?>? arguments]) async {
    if (!_session.isCurrent(_context)) throw StateError('Read lease revoked');
    final result = await _db.rawQuery(sql, arguments);
    if (!_session.isCurrent(_context)) throw StateError('Stale profile result');
    return result;
  }
}

class _ProfileConnection {
  final String uuid;
  final Database db;
  int leases = 0;
  Completer<void>? drained;
  _ProfileConnection(this.uuid, this.db);
}
