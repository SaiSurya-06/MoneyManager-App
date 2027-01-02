import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

/// The saved link to the partner's room, as the Drive backup carries it to a new phone: what is
/// needed to enter the room again, without the partner's data.
class PartnerConnection {
  static const _storage = FlutterSecureStorage();

  static Future<File> file() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/partner_sync_state.json');

  static String secretKey(String room) => 'partner-room-$room';

  /// Null when this phone is not connected to a partner. Throws when the link cannot be read, so
  /// that a passing problem is not taken for a disconnect.
  static Future<Map<String, dynamic>?> read() async {
    final state = await file();
    if (!await state.exists()) return null;
    final data = jsonDecode(await state.readAsString()) as Map<String, dynamic>;
    if (data['isConnected'] != true) return null;
    final name = '${data['partnerName'] ?? ''}';
    final stored = await _storage.read(key: secretKey('${data['roomCode']}'));
    final secrets = stored == null ? const <dynamic>[null, null] : jsonDecode(stored) as List<dynamic>;
    return _checked({
      'room': data['roomCode'],
      'slot': data['mySlot'],
      'url': data['webAppUrl'],
      'partner': name.isEmpty ? 'Partner' : name,
      // Older versions kept the secret in the file.
      'password': secrets[0] ?? data['syncPassword'],
      'salt': secrets[1] ?? data['syncSalt'],
    });
  }

  /// Connects this phone to the room in [connection]. Nothing is sent or loaded until the user syncs.
  static Future<void> restore(Object? connection) async {
    final link = _checked(connection);
    await _storage.write(
        key: secretKey(link['room'] as String), value: jsonEncode([link['password'], link['salt']]));
    final state = await file();
    final pending = await File('${state.path}.tmp').writeAsString(
        jsonEncode({
          'isConnected': true,
          'roomCode': link['room'],
          'mySlot': link['slot'],
          'webAppUrl': link['url'],
          'partnerName': link['partner'],
          'restoredFromDrive': true,
        }),
        flush: true);
    await pending.rename(state.path);
  }

  static Map<String, dynamic> _checked(Object? link) {
    if (link is Map<String, dynamic> &&
        link.values.every((value) => value is String && value.isNotEmpty) &&
        RegExp(r'^(?:[A-Za-z0-9]{6}|[A-Za-z0-9]{24})$').hasMatch('${link['room']}') &&
        (link['slot'] == 'A' || link['slot'] == 'B') &&
        link['password'] != null &&
        link['salt'] != null &&
        link['partner'] != null &&
        Uri.tryParse('${link['url']}')?.scheme == 'https') {
      return link;
    }
    throw const FormatException('The saved partner connection is incomplete.');
  }
}
