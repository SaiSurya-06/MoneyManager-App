import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/backup/backup_key.dart';

/// The encryption of everything the app keeps on Google Drive.
void main() {
  final content = utf8.encode('SQLite format 3 rent 12500 తెలుగు ' * 200);
  late BackupKey key;
  late Uint8List file;
  setUpAll(() async {
    key = await BackupKey.create('correct horse');
    file = await key.lock(content);
  });

  test('the password opens the file, also on another phone', () async {
    expect(await key.open(file), content);
    expect(await (await BackupKey.forFile(file, 'correct horse')).open(file), content);
    expect(await BackupKey.fromJson(key.toJson()).open(file), content);
  });

  test('nothing of the content can be read, and no two files are alike', () async {
    expect(latin1.decode(file), isNot(contains('rent')));
    expect(await key.lock(content), isNot(file));
    expect(BackupKey.isLocked(file), isTrue);
    expect(BackupKey.isLocked(content), isFalse);
  });

  test('a wrong password does not open it', () async {
    await expectLater((await BackupKey.forFile(file, 'wrong horse')).open(file), throwsFormatException);
    final other = await BackupKey.create('correct horse');
    expect(() => other.open(file), throwsA(isA<BackupLockedException>()));
  });

  test('a password that is easy to guess is not taken for a new backup', () {
    for (final weak in [
      'short', '12345678', '1234567890', '2580258025', '9876543210', 'password12', 'Password@2026',
      'aaaaaaaaaaaa', 'abcabcabcabc', 'qwertyuiop12', 'MoneyManager1', 'iloveyou1234',
    ]) {
      expect(backupPasswordProblem(weak), isNotNull, reason: weak);
    }
    for (final good in ['correct horse', 'blue rice 7 tigers', 'mK4-vq8Zt_2x', 'నా ఇల్లు చాలా బాగుంది']) {
      expect(backupPasswordProblem(good), isNull, reason: good);
    }
  });

  test('a changed, cut or unencrypted file is refused', () async {
    for (final at in [30, file.length ~/ 2, file.length - 1]) {
      await expectLater(key.open(Uint8List.fromList(file)..[at] ^= 1), throwsFormatException);
    }
    await expectLater(key.open(file.sublist(0, file.length - 5)), throwsFormatException);
    expect(() => key.open(content), throwsFormatException);
  });
}
