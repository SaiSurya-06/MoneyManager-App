import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/key_derivators/api.dart';
import 'package:pointycastle/key_derivators/pbkdf2.dart';
import 'package:pointycastle/macs/hmac.dart';

import 'profile_foundation.dart';

abstract class ProfileSecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SecureProfileSecretStore implements ProfileSecretStore {
  final FlutterSecureStorage storage;
  SecureProfileSecretStore(this.storage);

  @override
  Future<String?> read(String key) => storage.read(key: key);

  @override
  Future<void> write(String key, String value) => storage.write(key: key, value: value);
}

/// UUID credentials never reside in the finance file or ordinary exports.
/// An active-slot pointer changes only after a candidate is read back.
class UuidProfilePinAuthenticator implements ProfilePinAuthenticator {
  final ProfileRegistry registry;
  final ProfileSecretStore secrets;
  final ProfileClock clock;

  UuidProfilePinAuthenticator(this.registry, this.secrets, {ProfileClock? clock})
      : clock = clock ?? DateTime.now;

  String _key(String uuid, String suffix) => 'profile-pin-v1-$uuid-$suffix';

  Future<void> enroll(String uuid, String pin) async {
    final profile = await registry.find(uuid);
    if (profile == null || profile.legacyId != null ||
        profile.ledgerState != ProfileLedgerState.empty) {
      throw StateError('New empty UUID profile required');
    }
    if (await secrets.read(_key(uuid, 'active')) != null) {
      throw StateError('PIN already enrolled');
    }
    await _install(uuid, pin, 'a');
    await registry.markCredentialReady(uuid);
  }

  Future<void> changePin(String uuid, String previousPin, String nextPin) async {
    final profile = await registry.find(uuid);
    if (profile == null || !await verifyDestinationPin(profile, previousPin)) {
      throw StateError('Current profile PIN required');
    }
    final active = await secrets.read(_key(uuid, 'active'));
    if (active != 'a' && active != 'b') throw StateError('Credential pointer unavailable');
    await _install(uuid, nextPin, active == 'a' ? 'b' : 'a');
  }

  Future<void> _install(String uuid, String pin, String slot) async {
    if (pin.length < 4 || pin.length > 16 || !RegExp(r'^\d+$').hasMatch(pin)) {
      throw ArgumentError('PIN must contain 4 to 16 digits');
    }
    final random = Random.secure();
    final salt = Uint8List.fromList(List<int>.generate(16, (_) => random.nextInt(256)));
    final verifier = jsonEncode({
      'version': 1,
      'salt': base64Url.encode(salt),
      'hash': base64Url.encode(await compute(_deriveProfilePin, (pin, salt))),
    });
    final slotKey = _key(uuid, slot);
    await secrets.write(slotKey, verifier);
    if (await secrets.read(slotKey) != verifier) throw StateError('PIN staging failed');
    await secrets.write(_key(uuid, 'active'), slot);
    if (await secrets.read(_key(uuid, 'active')) != slot) {
      throw StateError('PIN activation failed');
    }
  }

  @override
  Future<bool> verifyDestinationPin(RegistryProfile profile, String pin) async {
    if (profile.legacyId != null || profile.ledgerState == ProfileLedgerState.revoked) {
      return false;
    }
    final uuid = profile.uuid;
    final lockKey = _key(uuid, 'lockout');
    final lock = await secrets.read(lockKey);
    var attempts = 0;
    if (lock != null) {
      final data = jsonDecode(lock) as Map<String, dynamic>;
      final untilMs = data['until'] as int?;
      if (untilMs != null && clock().millisecondsSinceEpoch < untilMs) return false;
      attempts = untilMs == null ? (data['attempts'] as int? ?? 0) : 0;
    }
    final active = await secrets.read(_key(uuid, 'active'));
    if (active != 'a' && active != 'b') throw StateError('UUID PIN not enrolled');
    final encoded = await secrets.read(_key(uuid, active!));
    if (encoded == null) throw StateError('UUID PIN verifier unavailable');
    final data = jsonDecode(encoded) as Map<String, dynamic>;
    if (data['version'] != 1) throw StateError('Unsupported PIN verifier');
    final salt = base64Url.decode(data['salt'] as String);
    final expected = base64Url.decode(data['hash'] as String);
    final actual = await compute(_deriveProfilePin, (pin, Uint8List.fromList(salt)));
    var difference = expected.length ^ actual.length;
    for (var i = 0; i < actual.length && i < expected.length; i++) {
      difference |= actual[i] ^ expected[i];
    }
    if (difference == 0) {
      await secrets.write(lockKey, jsonEncode({'attempts': 0, 'until': null}));
      return true;
    }
    attempts++;
    await secrets.write(lockKey, jsonEncode({
      'attempts': attempts,
      'until': attempts >= 5
          ? clock().add(const Duration(minutes: 30)).millisecondsSinceEpoch
          : null,
    }));
    return false;
  }

}

Uint8List _deriveProfilePin((String, Uint8List) input) {
  final pbkdf = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
    ..init(Pbkdf2Parameters(input.$2, 100000, 32));
  return pbkdf.process(Uint8List.fromList(utf8.encode(input.$1)));
}

class RoutedProfilePinAuthenticator implements ProfilePinAuthenticator {
  final ProfilePinAuthenticator legacy;
  final UuidProfilePinAuthenticator uuid;
  RoutedProfilePinAuthenticator(this.legacy, this.uuid);

  @override
  Future<bool> verifyDestinationPin(RegistryProfile profile, String pin) =>
      profile.legacyId == null
          ? uuid.verifyDestinationPin(profile, pin)
          : legacy.verifyDestinationPin(profile, pin);
}
