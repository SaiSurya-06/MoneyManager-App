import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'backup_key.dart';

/// Keeps the key of the backup password on this phone, so that the daily backup need not ask for it.
/// "Erase all data" clears it with the rest of the secure storage.
class BackupKeyStore {
  static const _storage = FlutterSecureStorage();
  static const _name = 'drive_backup_key';

  static Future<BackupKey?> load() async {
    final json = await _storage.read(key: _name);
    return json == null ? null : BackupKey.fromJson(json);
  }

  static Future<void> save(BackupKey key) => _storage.write(key: _name, value: key.toJson());
}
