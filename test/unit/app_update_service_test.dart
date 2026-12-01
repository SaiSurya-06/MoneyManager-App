import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:money_manager/core/updates/app_update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const release = 'v1.2.0-build84';
  const base =
      'https://github.com/SaiSurya-06/MoneyManager-App/releases/download/$release';
  const apk = 'Money-Manager-1.2.0-build84.apk';
  const metadataName = 'money-manager-update.json';
  const signatureName = 'money-manager-update.sig';
  const updates = MethodChannel('com.example.money_manager/app_updates');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final certificate = 'a' * 64;
  final contents = utf8.encode('isolated APK fixture');

  Map<String, dynamic> metadata() => {
        'schema': 1,
        'package': productionPackage,
        'version': '1.2.0',
        'code': 84,
        'minSdk': 26,
        'notes': 'Synthetic release',
        'classification': 'standard',
        'releasedAt': '2026-11-30T00:00:00Z',
        'commit': 'b' * 40,
        'certificate': certificate,
        'size': contents.length,
        'checksum': sha256.convert(contents).toString(),
        'url': '$base/$apk',
      };

  test(
      'accepts the exact production release asset and rejects changed identity',
      () {
    expect(AppRelease.fromVerifiedPayload(metadata(), release).code, 84);
    for (final change in <Map<String, Object>>[
      {'package': '$productionPackage.profile'},
      {'code': 83},
      {'url': 'https://example.com/update.apk'},
      {'certificate': 'not-a-digest'},
      {'checksum': 'broken'},
      {'schema': 8},
    ]) {
      expect(
          () => AppRelease.fromVerifiedPayload(
              {...metadata(), ...change}, release),
          throwsA(isA<UpdateException>()));
    }
    expect(
        isTrustedAssetRedirect(
            Uri.parse('https://release-assets.githubusercontent.com/fixture')),
        isTrue);
    expect(
        isTrustedAssetRedirect(Uri.parse(
            'https://release-assets.githubusercontent.com.example.com/fixture')),
        isFalse);
    expect(
        isTrustedAssetRedirect(
            Uri.parse('http://release-assets.githubusercontent.com/fixture')),
        isFalse);
  });

  late Directory folder;
  late bool signatureValid;
  late int nativeApkCalls;
  late int installerCalls;
  late bool production;
  late bool corrupt;
  late bool unauthorizedRedirect;
  late bool skipMetadata;
  late int installedCode;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() async {
    folder = await Directory.systemTemp.createTemp();
    signatureValid = true;
    production = true;
    corrupt = false;
    unauthorizedRedirect = false;
    skipMetadata = false;
    installedCode = 83;
    nativeApkCalls = 0;
    installerCalls = 0;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(paths, (_) async => folder.path);
    messenger.setMockMethodCallHandler(updates, (call) async {
      switch (call.method) {
        case 'installed':
          return {
            'version': '1.1.2',
            'code': installedCode,
            'sdk': 34,
            'certificate': certificate,
            'production': production
          };
        case 'verifyMetadata':
          return signatureValid;
        case 'verifyApk':
          nativeApkCalls++;
          return null;
        case 'installApk':
          installerCalls++;
          return 'permission';
        default:
          fail('Unexpected platform call');
      }
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(updates, null);
    debugDefaultTargetPlatformOverride = null;
    await folder.delete(recursive: true);
  });

  http.Client fixture() => MockClient((request) async {
        if (request.url.host == 'api.github.com') {
          return http.Response(
              jsonEncode({
                'tag_name': release,
                'draft': false,
                'prerelease': false,
                'assets': [
                  for (final asset in [
                    apk,
                    if (!skipMetadata) metadataName,
                    signatureName
                  ])
                    {
                      'name': asset,
                      'state': 'uploaded',
                      'size': contents.length,
                      'browser_download_url': '$base/$asset',
                    },
                ],
              }),
              200);
        }
        switch (request.url.pathSegments.last) {
          case metadataName:
            return http.Response(jsonEncode(metadata()), 200);
          case signatureName:
            return http.Response('synthetic detached signature', 200);
          case apk:
            if (unauthorizedRedirect) {
              return http.Response('', 302,
                  headers: {'location': 'https://example.com/file'});
            }
            final data = contents.toList();
            if (corrupt) data[0] = 0;
            return http.Response.bytes(data, 200);
          default:
            fail('Unexpected network request');
        }
      });

  test('verified update stays separate from installation consent', () async {
    await http.runWithClient(() async {
      final service = AppUpdateService();
      await service.check(manual: true);
      expect(service.available?.code, 84);
      await service.download();
      expect(service.ready, isTrue);
      expect(nativeApkCalls, 1);
      expect(installerCalls, 0);
      await service.install();
      expect(installerCalls, 1);
      expect(service.status, contains('tap Install again'));
    }, fixture);
  });

  test('rejects tampered metadata, corrupt APKs and unauthorized redirects',
      () async {
    await http.runWithClient(() async {
      final service = AppUpdateService();
      signatureValid = false;
      await service.check(manual: true);
      expect(service.available, isNull);
      expect(service.status, contains('signature'));
      signatureValid = true;
      await service.check(manual: true);

      corrupt = true;
      await service.download();
      expect(service.ready, isFalse);
      expect(service.status, contains('checksum'));
      expect(nativeApkCalls, 0);
      expect(
          await Directory('${folder.path}/money_manager_updates')
              .list()
              .isEmpty,
          isTrue);

      unauthorizedRedirect = true;
      await service.download();
      expect(service.status, contains('unauthorized'));
      expect(nativeApkCalls, 0);
      expect(installerCalls, 0);
    }, fixture);
  });

  test('declines unsigned releases, downgrades and development installs',
      () async {
    await http.runWithClient(() async {
      final service = AppUpdateService();
      skipMetadata = true;
      await service.check(manual: true);
      expect(service.available, isNull);

      skipMetadata = false;
      installedCode = 85;
      final newer = AppUpdateService();
      await newer.check(manual: true);
      expect(newer.available, isNull);
      expect(newer.status, 'You’re up to date.');

      production = false;
      final internal = AppUpdateService();
      await internal.check(manual: true);
      expect(internal.production, isFalse);
      expect(internal.available, isNull);
    }, fixture);
  });
}
