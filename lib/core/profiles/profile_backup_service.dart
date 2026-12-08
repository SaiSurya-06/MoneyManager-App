import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:encrypt/encrypt.dart' as encryption;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/key_derivators/api.dart';
import 'package:pointycastle/key_derivators/pbkdf2.dart';
import 'package:pointycastle/macs/hmac.dart';
import 'package:sqflite/sqflite.dart';

import '../database/database.dart';
import 'profile_foundation.dart';

/// Portable UUID ledger format. No legacy backup is accepted here.
class ProfileBackupService {
  final ProfileDatabaseManager manager;
  final ProfileSession session;

  ProfileBackupService(this.manager, this.session);

  Future<File> createEncryptedBackup(AuthorizedProfileContext context,
      File destination, String passphrase) async {
    if (passphrase.length < 12) throw ArgumentError('Backup passphrase is too short');
    if (p.extension(destination.path) != '.mmbackup') {
      throw ArgumentError('Profile backup must use the .mmbackup format');
    }
    final profileRoot = p.normalize(p.absolute(
        p.join(manager.root, 'profiles')));
    final outputPath = p.normalize(p.absolute(destination.path));
    if (p.isWithin(profileRoot, outputPath) || outputPath == profileRoot) {
      throw ArgumentError('Backup destination cannot be a profile ledger path');
    }
    await destination.parent.create(recursive: true);
    final resolvedParent = p.normalize(
        await destination.parent.resolveSymbolicLinks());
    if (p.isWithin(profileRoot, resolvedParent) || resolvedParent == profileRoot) {
      throw ArgumentError('Backup destination cannot resolve into profile ledgers');
    }
    final payload = await manager.withClosedProfileFile(context, (source) async {
      final staged = File(p.join(source.parent.path,
          '.backup-stage-${DateTime.now().microsecondsSinceEpoch}.db'));
      try {
        await source.copy(staged.path);
        await _stripNonFinancialState(staged);
        await _validateDatabase(staged);
        final bytes = await staged.readAsBytes();
        if (!session.isCurrent(context)) throw StateError('Profile session revoked');
        return compute(_seal, (context.uuid, bytes, passphrase));
      } finally {
        if (await staged.exists()) await staged.delete();
      }
    });
    if (!session.isCurrent(context)) throw StateError('Profile session revoked');
    await destination.parent.create(recursive: true);
    final temporary = File('${destination.path}.partial');
    try {
      await temporary.writeAsString(jsonEncode(payload), flush: true);
      if (!session.isCurrent(context)) throw StateError('Profile session revoked');
      await temporary.rename(destination.path);
      return destination;
    } finally {
      if (await temporary.exists()) await temporary.delete();
    }
  }

  /// A restore accepts only the original UUID and an explicit matching
  /// destination confirmation. Revocation prevents publication of staged data.
  Future<void> restoreEncryptedBackup(AuthorizedProfileContext context,
      File backup, String passphrase, String confirmedDestinationUuid) async {
    if (confirmedDestinationUuid != context.uuid) {
      throw StateError('Destination profile confirmation does not match');
    }
    final envelope = jsonDecode(await backup.readAsString()) as Map<String, dynamic>;
    if (envelope['format'] != 'mm-profile-sqlite-v1' ||
        envelope['uuid'] != context.uuid ||
        envelope['schema'] != AppDatabase.schemaVersion) {
      throw const FormatException('Incompatible profile backup');
    }
    final bytes = await compute(_open, (envelope, passphrase));
    await manager.withClosedProfileFile(context, (target) async {
      final stage = File('${target.path}.restore-stage');
      final rollback = File('${target.path}.restore-rollback');
      try {
        await stage.writeAsBytes(bytes, flush: true);
        await _validateDatabase(stage);
        if (!session.isCurrent(context)) throw StateError('Profile session revoked');
        if (await rollback.exists()) await rollback.delete();
        await target.rename(rollback.path);
        try {
          if (!session.isCurrent(context)) throw StateError('Profile session revoked');
          await stage.rename(target.path);
          if (!session.isCurrent(context)) {
            await target.delete();
            await rollback.rename(target.path);
            throw StateError('Profile session revoked during restore');
          }
        } catch (_) {
          if (!await target.exists()) await rollback.rename(target.path);
          rethrow;
        }
        if (await rollback.exists()) await rollback.delete();
      } finally {
        if (await stage.exists()) await stage.delete();
      }
    });
    // Existing provider containers must be discarded before the restored file
    // can be reopened. The destination PIN is required for the next session.
    session.lock();
  }

  Future<void> _validateDatabase(File file) async {
    final db = await openDatabase(file.path, readOnly: true, singleInstance: false);
    try {
      final integrity = await db.rawQuery('PRAGMA integrity_check');
      if (integrity.length != 1 || integrity.single.values.single != 'ok') {
        throw const FormatException('Backup integrity check failed');
      }
      final version = await db.getVersion();
      if (version != AppDatabase.schemaVersion) {
        throw const FormatException('Unsupported financial schema');
      }
      final names = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
          .map((row) => row['name']).toSet();
      if (names.contains('user_profile') ||
          !names.containsAll({'account', 'category', 'transaction_log', 'budget'})) {
        throw const FormatException('Backup contains credentials or lacks financial tables');
      }
    } finally {
      await db.close();
    }
  }

  Future<void> _stripNonFinancialState(File file) async {
    final db = await openDatabase(file.path, singleInstance: false);
    try {
      await db.execute('PRAGMA secure_delete = ON');
      await db.transaction((txn) async {
        for (final table in const [
          'partner_snapshot', 'sync_queue', 'report_history',
          'monthly_report_catalog', 'backup_metadata',
        ]) {
          await txn.delete(table);
        }
      });
      await db.execute('VACUUM');
    } finally {
      await db.close();
    }
  }
}

Map<String, Object> _seal((String, Uint8List, String) input) {
  final (uuid, bytes, passphrase) = input;
  final random = Random.secure();
  final salt = Uint8List.fromList(List.generate(16, (_) => random.nextInt(256)));
  final nonce = encryption.IV.fromSecureRandom(12);
  final key = _deriveKey(passphrase, salt);
  final aad = Uint8List.fromList(utf8.encode('mm-profile-sqlite-v1:$uuid:${AppDatabase.schemaVersion}'));
  final ciphertext = encryption.Encrypter(encryption.AES(key, mode: encryption.AESMode.gcm))
      .encryptBytes(bytes, iv: nonce, associatedData: aad).bytes;
  return {
    'format': 'mm-profile-sqlite-v1',
    'uuid': uuid,
    'schema': AppDatabase.schemaVersion,
    'kdf': 'pbkdf2-sha256-100000',
    'cipher': 'aes-256-gcm',
    'salt': base64Encode(salt),
    'nonce': base64Encode(nonce.bytes),
    'data': base64Encode(ciphertext),
  };
}

Uint8List _open((Map<String, dynamic>, String) input) {
  final (envelope, passphrase) = input;
  if (envelope['kdf'] != 'pbkdf2-sha256-100000' ||
      envelope['cipher'] != 'aes-256-gcm') {
    throw const FormatException('Unsupported backup encryption');
  }
  final salt = base64Decode(envelope['salt'] as String);
  final nonce = base64Decode(envelope['nonce'] as String);
  final ciphertext = base64Decode(envelope['data'] as String);
  if (salt.length != 16 || nonce.length != 12 || ciphertext.length < 16) {
    throw const FormatException('Invalid backup envelope');
  }
  final uuid = envelope['uuid'] as String;
  final aad = Uint8List.fromList(utf8.encode('mm-profile-sqlite-v1:$uuid:${AppDatabase.schemaVersion}'));
  try {
    return Uint8List.fromList(encryption.Encrypter(encryption.AES(_deriveKey(passphrase, salt),
        mode: encryption.AESMode.gcm)).decryptBytes(
      encryption.Encrypted(ciphertext),
      iv: encryption.IV(nonce), associatedData: aad,
    ));
  } catch (_) {
    throw const FormatException('Backup authentication failed');
  }
}

encryption.Key _deriveKey(String passphrase, Uint8List salt) {
  final kdf = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
    ..init(Pbkdf2Parameters(salt, 100000, 32));
  return encryption.Key(kdf.process(Uint8List.fromList(utf8.encode(passphrase))));
}
