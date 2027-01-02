import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' show AESEngine, CTRStreamCipher, KeyParameter, PBKDF2KeyDerivator, ParametersWithIV, Pbkdf2Parameters, SHA256Digest;
import 'package:pointycastle/export.dart' as pc show HMac;

/// This file was encrypted with another password than the one this phone has.
class BackupLockedException implements Exception {
  const BackupLockedException();
  @override
  String toString() => 'The backup needs its password.';
}

const _runs = ['abcdefghijklmnopqrstuvwxyz', '01234567890', 'qwertyuiop', 'asdfghjkl', 'zxcvbnm'];
final _easyParts = [
  ..._runs,
  for (final run in _runs) run.split('').reversed.join(),
];
final _easyWords = RegExp('passw[o0]rd|pass|welcome|iloveyou|love|admin|login|letmein|secret|'
    'money|manager|backup|google|drive|india');

/// Why [password] is too weak for a file that others can try to open for years, or null when it is
/// good enough. Words, rows of keys and repeats that everybody tries first do not count.
String? backupPasswordProblem(String password) {
  if (password.length < 10) return 'Use at least 10 characters.';
  if (!password.contains(RegExp(r'\p{L}', unicode: true))) return 'Use letters too, not only numbers.';
  final text = password.toLowerCase().replaceAll(_easyWords, ' ');
  final counted = <String>{};
  for (var at = 0; at < text.length;) {
    var end = at + 1;
    while (end < text.length && _easyParts.any((part) => part.contains(text.substring(at, end + 1)))) {
      end++;
    }
    if (end - at < 3) end = at + 1;
    if (end == at + 1 && text[at] != ' ') counted.add(text[at]);
    at = end;
  }
  return counted.length < 5 ? 'This password is too easy to guess. Try a few words that only you would put together.' : null;
}

/// Encrypts what the app keeps on Google Drive. It is made from the user's backup password, which
/// is not kept: losing it means that the files cannot be opened on another phone.
///
/// A file is: the mark, the salt of the password, a random start value, the packed content encrypted
/// with AES-256-CTR, and an HMAC-SHA-256 over all of it. A changed file is refused.
class BackupKey {
  BackupKey._(this.salt, this._bytes);

  /// Base64. Says which password a file belongs to, without telling anything about it.
  final String salt;
  final Uint8List _bytes; // 32 to encrypt, 32 to authenticate

  static final _mark = ascii.encode('MMLOCK1\n');
  static const _saltLength = 16, _ivLength = 16, _macLength = 32, _rounds = 200000;
  static final _header = _mark.length + _saltLength + _ivLength;

  factory BackupKey.fromJson(String json) {
    final [salt, bytes] = jsonDecode(json) as List<dynamic>;
    return BackupKey._(salt as String, base64Decode(bytes as String));
  }
  String toJson() => jsonEncode([salt, base64Encode(_bytes)]);

  static Future<BackupKey> create(String password) => _derive(password, _random(_saltLength));

  /// The key [password] gives for [file]. Whether it is the right one, [open] tells.
  static Future<BackupKey> forFile(Uint8List file, String password) => _derive(password, _saltOf(file));

  static Future<BackupKey> _derive(String password, Uint8List salt) async => BackupKey._(
      base64Encode(salt),
      await Isolate.run(() {
        final slow = (PBKDF2KeyDerivator(pc.HMac(SHA256Digest(), 64))..init(Pbkdf2Parameters(salt, _rounds, 32)))
            .process(utf8.encode(password));
        List<int> part(String use) => Hmac(sha256, slow).convert(ascii.encode(use)).bytes;
        return Uint8List.fromList([...part('encrypt'), ...part('authenticate')]);
      }));

  static bool isLocked(List<int> file) {
    if (file.length < _header + _macLength) return false;
    for (var i = 0; i < _mark.length; i++) {
      if (file[i] != _mark[i]) return false;
    }
    return true;
  }

  Future<Uint8List> lock(List<int> content) {
    final (salt, bytes) = (base64Decode(this.salt), _bytes);
    return Isolate.run(() {
      final iv = _random(_ivLength);
      final data = _cipher(bytes, iv, Uint8List.fromList(gzip.encode(content)));
      final file = Uint8List(_header + data.length + _macLength)
        ..setAll(0, _mark)
        ..setAll(_mark.length, salt)
        ..setAll(_header - _ivLength, iv)
        ..setAll(_header, data);
      final end = file.length - _macLength;
      return file..setAll(end, _mac(bytes, Uint8List.sublistView(file, 0, end)));
    });
  }

  /// Throws [BackupLockedException] when [file] belongs to another password, and [FormatException]
  /// when it is damaged, was changed, or is not encrypted at all.
  Future<Uint8List> open(Uint8List file) {
    if (!isLocked(file)) throw const FormatException('Not an encrypted backup.');
    if (base64Encode(_saltOf(file)) != salt) throw const BackupLockedException();
    final bytes = _bytes;
    return Isolate.run(() {
      final end = file.length - _macLength;
      final mac = _mac(bytes, Uint8List.sublistView(file, 0, end));
      var difference = 0;
      for (var i = 0; i < _macLength; i++) {
        difference |= mac[i] ^ file[end + i];
      }
      if (difference != 0) throw const FormatException('The backup is damaged, or the password is wrong.');
      final iv = Uint8List.sublistView(file, _header - _ivLength, _header);
      return Uint8List.fromList(gzip.decode(_cipher(bytes, iv, Uint8List.sublistView(file, _header, end))));
    });
  }

  static Uint8List _saltOf(Uint8List file) =>
      Uint8List.fromList(file.sublist(_mark.length, _mark.length + _saltLength));

  static List<int> _mac(Uint8List key, List<int> body) => Hmac(sha256, key.sublist(32)).convert(body).bytes;

  static Uint8List _cipher(Uint8List key, Uint8List iv, Uint8List data) =>
      (CTRStreamCipher(AESEngine())..init(true, ParametersWithIV(KeyParameter(key.sublist(0, 32)), iv)))
          .process(data);

  static Uint8List _random(int length) {
    final random = Random.secure();
    return Uint8List.fromList([for (var i = 0; i < length; i++) random.nextInt(256)]);
  }
}
