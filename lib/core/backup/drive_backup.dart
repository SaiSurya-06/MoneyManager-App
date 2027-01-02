import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../database/database.dart';
import '../sync/partner_connection.dart';
import '../utils/app_logger.dart';
import 'backup_key.dart';
import 'backup_key_store.dart';
import 'backup_service.dart';

/// What the Settings tile shows. [failed]: the last try did not work. [signInNeeded]: Google
/// no longer accepts the saved sign-in, so nothing is backed up until the user connects again.
class DriveBackupStatus {
  final bool connected;

  /// The Google account: a new phone has to choose the same one.
  final String? email;
  final DateTime? lastBackup;
  final bool failed;
  final bool signInNeeded;

  /// The user has set a backup password.
  final bool encrypted;
  const DriveBackupStatus(
      {this.connected = false,
      this.email,
      this.lastBackup,
      this.failed = false,
      this.signInNeeded = false,
      this.encrypted = false});
}

/// [locked]: it was encrypted with another password than this phone has.
enum PartnerLoad { connected, locked, nothingSaved, failed }

enum DriveOutcome {
  /// Not connected, or nothing new to store.
  nothing,
  uploaded,

  /// This phone was empty, so the backup was loaded.
  restored,

  /// Drive holds data of another phone that this one has not loaded. Nothing was uploaded.
  newerOnDrive,

  /// The backup was encrypted with a password this phone does not have yet.
  locked,

  /// Nothing is stored before the user sets a backup password.
  passwordToSet,
  cancelled,
  failed,
}

/// The automatic backup to the user's own Google Drive.
///
/// Connected once, the ledger is stored whenever it changed: when the app is unlocked and when
/// it is left. Each day has its own file and the last [keptFiles] are kept. A backup of another
/// phone is never replaced before the user has loaded it or chosen this phone's data, so an
/// empty or older phone cannot destroy it.
///
/// Everything is encrypted with a password that only the user knows, see [BackupKey]. A phone that was
/// connected before there was a password goes on without one until it is set, as no backup at all
/// would be worse.
///
/// The link to the partner's room has its own file, so that a new phone is connected again too. It is
/// only stored encrypted, and never part of the database copy, which the user can also export.
class DriveBackup {
  DriveBackup({Future<drive.DriveApi?> Function()? api, Future<bool> Function()? signIn, DateTime Function()? clock})
      : _api = api ?? BackupService.instance.driveApi,
        _signIn = signIn ?? BackupService.instance.signIn,
        _clock = clock ?? DateTime.now;

  static final DriveBackup instance = DriveBackup();

  static const keptFiles = 7;
  static const _prefix = 'money_manager_backup';
  static const partnerFile = 'partner_connection.json';
  static const _timeout = Duration(minutes: 2);

  // Secure storage: a restore must not carry it to another phone, and Erase All clears it.
  static const _key = 'drive_auto_backup';
  static const _storage = FlutterSecureStorage();

  final Future<drive.DriveApi?> Function() _api;
  final Future<bool> Function() _signIn;
  final DateTime Function() _clock;

  final status = ValueNotifier(const DriveBackupStatus());

  PartnerLoad? _partner;

  /// What came of the partner connection with the last restore; null when there was none. Told once.
  PartnerLoad? takePartner() {
    final found = _partner;
    _partner = null;
    return found;
  }

  bool _encrypted = false;
  bool _asked = false;

  /// Whether to ask for a backup password now. Once each time the app is started.
  bool takePasswordQuestion() {
    if (_asked || _encrypted || !status.value.connected) return false;
    return _asked = true;
  }

  // One at a time: leaving and reopening the app can ask twice within a second.
  Future<void> _last = Future.value();
  Future<T> _queued<T>(Future<T> Function() work) {
    final result = _last.then((_) => work());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Map<String, dynamic>> _load() async {
    final text = await _storage.read(key: _key);
    _encrypted = await BackupKeyStore.load() != null;
    return text == null ? {} : jsonDecode(text) as Map<String, dynamic>;
  }

  Future<void> _save(Map<String, dynamic> saved) async {
    await _storage.write(key: _key, value: jsonEncode(saved));
    _show(saved);
  }

  void _show(Map<String, dynamic> saved, {bool failed = false, bool signInNeeded = false}) =>
      status.value = DriveBackupStatus(
        connected: saved['connected'] == true,
        email: saved['email'] as String?,
        lastBackup: DateTime.tryParse(saved['at'] as String? ?? ''),
        failed: failed,
        signInNeeded: signInNeeded,
        encrypted: _encrypted,
      );

  /// Reads whether this phone is connected, for the Settings tile.
  Future<void> refreshStatus() async {
    try {
      final saved = await _load();
      if (status.value.connected != (saved['connected'] == true) || status.value.lastBackup == null) _show(saved);
    } catch (e) {
      AppLogger.w('Drive connection not read (${e.runtimeType})', tag: 'DriveBackup');
    }
  }

  /// Signs in and turns the daily backup on. An empty phone loads the backup straight away.
  Future<DriveOutcome> connect() => _queued(() async {
        try {
          // The old sign-in was refused, so Google has to ask again.
          if (status.value.signInNeeded) await BackupService.instance.signOut();
          if (!await _signIn()) return DriveOutcome.cancelled;
          final device = (await _load())['device'] ?? _newDeviceId();
          // Without the older marks: this can be another Google account.
          final email = BackupService.instance.currentUser?.email;
          await _save({'connected': true, 'device': device, if (email != null) 'email': email});
        } catch (e) {
          AppLogger.w('Drive connection failed (${e.runtimeType})', tag: 'DriveBackup');
          return DriveOutcome.failed;
        }
        return _run(connecting: true);
      });

  /// Goes on with [connect] after the user has given the password of the backup.
  Future<DriveOutcome> continueConnecting() => _queued(() => _run(connecting: true));

  /// From now on everything is encrypted with [password], also what is on Drive already.
  Future<DriveOutcome> setPassword(String password) => _queued(() async {
        try {
          await BackupKeyStore.save(await BackupKey.create(password));
        } catch (e) {
          AppLogger.w('Backup password not set (${e.runtimeType})', tag: 'DriveBackup');
          return DriveOutcome.failed;
        }
        return _run(force: true);
      });

  /// Takes over [password] if it opens the newest backup, or the file [name]. Null when Drive could
  /// not be read.
  Future<bool?> unlock(String password, {String? name}) => _queued(() async {
        try {
          final api = await _api();
          if (api == null) return null;
          final file = name == null
              ? (await _files(api)).firstOrNull
              : (await _list(api)).where((f) => f.id != null && f.name == name).firstOrNull;
          if (file == null) return null;
          final content = await _download(api, file);
          if (!BackupKey.isLocked(content)) return true;
          final key = await BackupKey.forFile(content, password);
          try {
            await key.open(content);
          } on FormatException {
            return false;
          }
          await BackupKeyStore.save(key);
          return true;
        } catch (e) {
          AppLogger.w('Backup not opened (${e.runtimeType})', tag: 'DriveBackup');
          return null;
        }
      });

  Future<void> disconnect() => _queued(() async {
        final device = (await _load())['device'];
        await BackupService.instance.signOut();
        await _save({'device': device});
      });

  /// Stores the ledger if it changed. [leaving]: the app goes to the background, where a phone
  /// allows a few seconds only, so Drive is not asked for news when there is nothing to store.
  Future<DriveOutcome> run({bool leaving = false, bool force = false}) =>
      _queued(() => _run(leaving: leaving, force: force));

  Future<DriveOutcome> _run({bool leaving = false, bool force = false, bool connecting = false}) async {
    var saved = <String, dynamic>{};
    try {
      saved = await _load();
      if (saved['connected'] != true) return DriveOutcome.nothing;
      final key = await BackupKeyStore.load();
      final last = DateTime.tryParse(saved['at'] as String? ?? '');
      // Connected without a password: only a phone that has backups from before there was one goes on.
      final waits = key == null && last == null;
      final due = force ||
          last == null ||
          _clock().difference(last).abs() >= const Duration(days: 1) ||
          saved['ledger'] != await _ledgerMark() ||
          key != null && saved['key'] != key.salt ||
          await _partnerChanged(saved);
      if (leaving && (!due || waits)) return DriveOutcome.nothing;

      final api = await _api();
      if (api == null) {
        _show(saved, signInNeeded: true);
        return DriveOutcome.failed;
      }
      final files = await _files(api);
      final newest = files.firstOrNull;
      final empty = await _isEmpty();
      if (newest != null) {
        if (connecting && empty) {
          return (await _restore(api, newest, saved)).success ? DriveOutcome.restored : DriveOutcome.failed;
        }
        if (_deviceOf(newest) != saved['device'] && _markOf(newest) != saved['seen']) return DriveOutcome.newerOnDrive;
      }
      if (waits) {
        _show(saved);
        return DriveOutcome.passwordToSet;
      }
      if (!due || empty) {
        _show(saved);
        return DriveOutcome.nothing;
      }
      await _upload(api, files, saved);
      return DriveOutcome.uploaded;
    } on BackupLockedException {
      _show(saved);
      return DriveOutcome.locked;
    } catch (e) {
      // Usually no internet. The next unlock tries again.
      AppLogger.w('Drive backup failed (${e.runtimeType})', tag: 'DriveBackup');
      // While leaving, another backup or the share sheet can be the reason: not worth a warning.
      if (!leaving || _refused(e)) _show(saved, failed: true, signInNeeded: _refused(e));
      return DriveOutcome.failed;
    }
  }

  /// Google no longer lets the app in, for example because the user removed its access.
  static bool _refused(Object e) => switch (e) {
        // 403 is also a full Drive, which signing in again would not help.
        drive.DetailedApiRequestError(:final status, :final errors) => status == 401 ||
            status == 403 && errors.any((error) => error.reason == 'insufficientPermissions'),
        PlatformException(:final code) =>
          const ['sign_in_required', 'user_recoverable_auth', 'failed_to_recover_auth'].contains(code),
        _ => false,
      };

  /// Replaces this phone's data with the newest backup on Drive, whichever phone made it.
  /// Throws [BackupLockedException] when its password is needed first.
  Future<RestoreResult> restoreNewest() => _queued(() async {
        try {
          final api = await _api();
          final newest = api == null ? null : (await _files(api)).firstOrNull;
          if (newest == null) {
            return RestoreResult(
              success: false,
              message: 'No backup',
              errorMessage: api == null
                  ? 'Connect to Google Drive first.'
                  : 'There is no backup on this Google Drive yet.',
            );
          }
          return await _restore(api!, newest, await _load());
        } on BackupLockedException {
          rethrow;
        } catch (e) {
          AppLogger.w('Drive restore failed (${e.runtimeType})', tag: 'DriveBackup');
          return const RestoreResult(
            success: false,
            message: 'Restore failed',
            errorMessage: 'Could not load the backup from Google Drive. Your data is unchanged.',
          );
        }
      });

  /// The user prefers this phone's data over the newer backup of another phone, which stays on
  /// Drive as an older file.
  Future<DriveOutcome> keepThisPhone() => _queued(() async {
        try {
          final api = await _api();
          final newest = api == null ? null : (await _files(api)).firstOrNull;
          if (newest != null) await _save({...await _load(), 'seen': _markOf(newest)});
        } catch (e) {
          AppLogger.w('Drive backup failed (${e.runtimeType})', tag: 'DriveBackup');
          return DriveOutcome.failed;
        }
        return _run(force: true);
      });

  Future<void> _upload(drive.DriveApi api, List<drive.File> files, Map<String, dynamic> saved) async {
    final now = _clock();
    final day = now.toIso8601String().substring(0, 10);
    final device = saved['device'] as String;
    final key = await BackupKeyStore.load();
    String? mark;
    await BackupService.instance.withSqliteSnapshot((snapshot) async {
      mark = await _ledgerMark(); // a change made during the upload is stored next time
      final content = await snapshot.readAsBytes();
      // A file that is not encrypted yet is never updated: Drive keeps its earlier content for a while.
      final today = files
          .where((f) => _deviceOf(f) == device && _dayOf(f) == day && (key == null || _lockOf(f) != null))
          .firstOrNull;
      await _store(api, key == null ? content : await key.lock(content),
          replace: today, name: '${_prefix}_$day.db', about: {'device': device, 'day': day, if (key != null) 'lock': key.salt});
    });
    saved = {...saved, 'at': now.toIso8601String(), 'ledger': mark, 'key': key?.salt};
    await _save(saved);
    await _storePartner(api, saved);
    // Only after a good upload. What does not work now is done next time.
    try {
      for (final old in (await _files(api)).skip(keptFiles)) {
        await api.files.delete(old.id!).timeout(_timeout);
      }
      if (key != null) await _encryptOlder(api, key, device, day);
    } catch (e) {
      AppLogger.w('Old Drive backups not tidied (${e.runtimeType})', tag: 'DriveBackup');
    }
  }

  /// Replaces what was stored before there was a password by encrypted files of the same date.
  Future<void> _encryptOlder(drive.DriveApi api, BackupKey key, String device, String day) async {
    for (final old in await _list(api)) {
      if (old.id == null || !(old.name ?? '').startsWith(_prefix) || _lockOf(old) != null) continue;
      // Today's file of this phone was just stored again.
      if (!(_deviceOf(old) == device && _dayOf(old) == day)) {
        await _store(api, await key.lock(await _download(api, old)),
            name: old.name!,
            about: {
              if (_deviceOf(old) case final device?) 'device': device,
              if (_dayOf(old) case final day?) 'day': day,
              'lock': key.salt,
            },
            modified: old.modifiedTime);
      }
      await api.files.delete(old.id!).timeout(_timeout);
    }
  }

  Future<void> _store(drive.DriveApi api, List<int> content,
      {drive.File? replace, required String name, required Map<String, String> about, DateTime? modified}) async {
    final media = drive.Media(Stream.value(content), content.length);
    final file = drive.File()
      ..appProperties = about
      ..modifiedTime = modified;
    await (replace != null
            ? api.files.update(file, replace.id!, uploadMedia: media)
            : api.files.create(
                file
                  ..name = name
                  ..parents = ['appDataFolder'],
                uploadMedia: media))
        .timeout(_timeout);
  }

  Future<Uint8List> _download(drive.DriveApi api, drive.File file) async {
    final media = await api.files
        .get(file.id!, downloadOptions: drive.DownloadOptions.fullMedia)
        .timeout(_timeout) as drive.Media;
    final bytes = BytesBuilder(copy: false);
    await media.stream.forEach(bytes.add).timeout(_timeout);
    return bytes.takeBytes();
  }

  Future<RestoreResult> _restore(drive.DriveApi api, drive.File file, Map<String, dynamic> saved) async {
    var content = await _download(api, file);
    final locked = BackupKey.isLocked(content);
    final key = locked ? await BackupKeyStore.load() : null;
    if (locked) content = await (key ?? (throw const BackupLockedException())).open(content);
    final download = File(p.join((await getTemporaryDirectory()).path, 'downloaded_drive_backup.db'));
    try {
      await download.writeAsBytes(content);
      final result = await BackupService.instance.restoreFromFile(download);
      if (result.success) {
        saved = {
          ...saved,
          'seen': _markOf(file),
          'at': (file.modifiedTime ?? _clock()).toLocal().toIso8601String(),
          'ledger': await _ledgerMark(),
          'key': key?.salt,
        };
        await _save(saved);
        _partner = await _restorePartner(api, saved);
        await _storePartner(api, saved); // the file is this phone's from now on
      }
      return result;
    } finally {
      if (await download.exists()) await download.delete();
    }
  }

  /// Connects this phone to the partner whose connection is on Drive. Nothing is sent to the partner.
  Future<PartnerLoad> loadPartner() => _queued(() async {
        try {
          final api = await _api();
          if (api == null || await PartnerConnection.read() != null) return PartnerLoad.failed;
          final file = await _partnerFile(api);
          final result = file == null ? PartnerLoad.nothingSaved : await _takePartner(api, file);
          if (result == PartnerLoad.connected) await _storePartner(api, await _load());
          return result;
        } catch (e) {
          AppLogger.w('Partner connection not loaded (${e.runtimeType})', tag: 'DriveBackup');
          return PartnerLoad.failed;
        }
      });

  /// Part of a restore: null when there is nothing to take over. A file this phone stored itself does
  /// not count, as the user has disconnected since.
  Future<PartnerLoad?> _restorePartner(drive.DriveApi api, Map<String, dynamic> saved) async {
    try {
      if (await PartnerConnection.read() != null) return null;
      final file = await _partnerFile(api);
      return file == null || _deviceOf(file) == saved['device'] ? null : await _takePartner(api, file);
    } catch (e) {
      AppLogger.w('Partner connection not restored (${e.runtimeType})', tag: 'DriveBackup');
      return PartnerLoad.failed;
    }
  }

  Future<PartnerLoad> _takePartner(drive.DriveApi api, drive.File file) async {
    final content = await _download(api, file);
    final key = await BackupKeyStore.load();
    if (key == null) return PartnerLoad.locked;
    try {
      await PartnerConnection.restore(jsonDecode(utf8.decode(await key.open(content))));
      return PartnerLoad.connected;
    } on BackupLockedException {
      return PartnerLoad.locked;
    }
  }

  /// What belongs on Drive: nothing without a partner, and nothing before there is a password.
  static Future<({Map<String, dynamic> connection, BackupKey key})?> _partnerToStore() async {
    final key = await BackupKeyStore.load();
    final connection = key == null ? null : await PartnerConnection.read();
    return connection == null ? null : (connection: connection, key: key!);
  }

  static String _partnerMark(({Map<String, dynamic> connection, BackupKey key})? partner) => partner == null
      ? 'none'
      : sha256.convert(utf8.encode(jsonEncode([partner.connection, partner.key.salt]))).toString();

  static Future<bool> _partnerChanged(Map<String, dynamic> saved) async {
    try {
      return (saved['partner'] ?? 'none') != _partnerMark(await _partnerToStore());
    } catch (e) {
      AppLogger.w('Partner connection not read (${e.runtimeType})', tag: 'DriveBackup');
      return false;
    }
  }

  /// Keeps the partner file on Drive equal to this phone's connection. A problem here does not fail
  /// the backup: without the new mark, the next run tries again.
  Future<void> _storePartner(drive.DriveApi api, Map<String, dynamic> saved) async {
    try {
      final partner = await _partnerToStore();
      final mark = _partnerMark(partner);
      if (saved['partner'] == mark) return;
      final file = await _partnerFile(api);
      if (partner != null) {
        await _store(api, await partner.key.lock(utf8.encode(jsonEncode(partner.connection))),
            replace: file, name: partnerFile, about: {'device': saved['device'] as String, 'lock': partner.key.salt});
      } else if (file != null && _deviceOf(file) == saved['device']) {
        // Only its own: disconnecting the old phone must not take the link from the new one.
        await api.files.delete(file.id!).timeout(_timeout);
      }
      await _save({...saved, 'partner': mark});
    } catch (e) {
      AppLogger.w('Partner connection not stored (${e.runtimeType})', tag: 'DriveBackup');
    }
  }

  Future<drive.File?> _partnerFile(drive.DriveApi api) async =>
      (await _list(api)).where((f) => f.id != null && f.name == partnerFile).firstOrNull;

  /// The database backups on Drive, newest first.
  Future<List<drive.File>> _files(drive.DriveApi api) async => [
        for (final f in await _list(api))
          if (f.id != null && (f.name ?? '').startsWith(_prefix) && f.name!.endsWith('.db')) f,
      ];

  Future<List<drive.File>> _list(drive.DriveApi api) async {
    final list = await api.files
        .list(
          spaces: 'appDataFolder',
          q: 'trashed = false',
          orderBy: 'modifiedTime desc',
          pageSize: 100,
          $fields: 'files(id,name,modifiedTime,appProperties)',
        )
        .timeout(_timeout);
    return list.files ?? const [];
  }

  static String? _deviceOf(drive.File file) => file.appProperties?['device'];
  static String? _dayOf(drive.File file) => file.appProperties?['day'];
  static String? _lockOf(drive.File file) => file.appProperties?['lock'];
  static String _markOf(drive.File file) => '${file.id}@${file.modifiedTime?.toUtc().toIso8601String()}';

  static String _newDeviceId() {
    final random = Random.secure();
    return [for (var i = 0; i < 12; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
  }

  /// Changes with every write to the ledger. The start of the file holds SQLite's own change
  /// counter, as a file time alone can miss a write within the same second.
  static Future<String> _ledgerMark() async {
    final path = await AppDatabase.instance.existingDatabasePath();
    final marks = <String>[];
    for (final file in [File(path), File('$path-wal')]) {
      final stat = await file.stat();
      if (stat.size <= 0) continue;
      final start = await file.openRead(0, 32).expand((bytes) => bytes).toList();
      marks.add('${stat.modified.millisecondsSinceEpoch}/${stat.size}/${base64Encode(start.skip(16).toList())}');
    }
    return marks.join(' ');
  }

  static Future<bool> _isEmpty() async {
    final db = await AppDatabase.instance.database;
    for (final table in const ['transaction_log', 'account', 'budget', 'savings_goal', 'debt_loan']) {
      if ((Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM $table')) ?? 0) > 0) return false;
    }
    return true;
  }
}
