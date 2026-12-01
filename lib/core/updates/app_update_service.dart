import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

const productionPackage = 'com.example.money_manager';
const _repository = 'SaiSurya-06/MoneyManager-App';
const _metadataName = 'money-manager-update.json';
const _signatureName = 'money-manager-update.sig';

class UpdateException implements Exception {
  const UpdateException(this.message);
  final String message;
}

class AppRelease {
  const AppRelease({
    required this.version,
    required this.code,
    required this.notes,
    required this.size,
    required this.url,
    required this.checksum,
    required this.certificate,
    required this.minSdk,
    required this.classification,
    required this.releasedAt,
    required this.commit,
  });

  final String version;
  final int code;
  final String notes;
  final int size;
  final Uri url;
  final String checksum;
  final String certificate;
  final int minSdk;
  final String classification;
  final DateTime releasedAt;
  final String commit;

  factory AppRelease.fromVerifiedPayload(
      Map<String, dynamic> value, String tag) {
    final version = value['version'];
    final code = value['code'];
    final size = value['size'];
    final notes = value['notes'];
    final minSdk = value['minSdk'];
    final releaseDate = DateTime.tryParse('${value['releasedAt']}');
    final classification = value['classification'];
    final commit = value['commit'];
    final declaredUrl = Uri.tryParse('${value['url']}');
    if (value['schema'] != 1 ||
        value['package'] != productionPackage ||
        version is! String ||
        !RegExp(r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$')
            .hasMatch(version) ||
        code is! int ||
        code < 1 ||
        code > 2100000000 ||
        tag != 'v$version-build$code' ||
        size is! int ||
        size < 1 ||
        size > 512 * 1024 * 1024 ||
        notes is! String ||
        notes.length > 12000 ||
        minSdk is! int ||
        minSdk < 26 ||
        releaseDate == null ||
        !{'standard', 'security'}.contains(classification) ||
        commit is! String ||
        !RegExp(r'^[a-f0-9]{40}$').hasMatch(commit) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch('${value['checksum']}') ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch('${value['certificate']}') ||
        declaredUrl !=
            _assetUrl(tag, 'Money-Manager-$version-build$code.apk')) {
      throw const UpdateException(
          'Release metadata is invalid or does not describe a production APK.');
    }
    return AppRelease(
        version: version,
        code: code,
        notes: notes,
        size: size,
        url: declaredUrl!,
        checksum: value['checksum'] as String,
        certificate: value['certificate'] as String,
        minSdk: minSdk,
        classification: classification as String,
        releasedAt: releaseDate,
        commit: commit);
  }
}

Uri _assetUrl(String tag, String asset) =>
    Uri.https('github.com', '/$_repository/releases/download/$tag/$asset');

bool isTrustedAssetRedirect(Uri uri) =>
    uri.scheme == 'https' &&
    uri.port == 443 &&
    uri.userInfo.isEmpty &&
    uri.fragment.isEmpty &&
    {'release-assets.githubusercontent.com', 'objects.githubusercontent.com'}
        .contains(uri.host);

Future<String> _checksum(String path) async =>
    (await sha256.bind(File(path).openRead()).single).toString();

class AppUpdateService extends ChangeNotifier {
  AppUpdateService({this.checkInterval = const Duration(hours: 24)});
  static final instance = AppUpdateService();
  static const _platform =
      MethodChannel('com.example.money_manager/app_updates');
  final Duration checkInterval;

  bool automatic = true;
  bool production = false;
  bool checking = false;
  bool downloading = false;
  bool ready = false;
  bool _initialized = false;
  Future<void>? _initialization;
  bool _cancelled = false;
  String currentVersion = '—';
  int currentCode = 0;
  int received = 0;
  DateTime? lastChecked;
  AppRelease? available;
  String? status;
  http.Client? _downloadClient;
  Directory? _pendingDirectory;
  String? _pendingPath;
  int _sdk = 0;
  String? _certificate;

  Future<void> initialize() =>
      _initialization ??= _initialize().whenComplete(() {
        _initialization = null;
      });

  Future<void> _initialize() async {
    if (_initialized ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) return;
    final info = await _platform.invokeMapMethod<String, dynamic>('installed');
    if (info == null) return;
    currentVersion = info['version'] as String;
    currentCode = info['code'] as int;
    _sdk = info['sdk'] as int;
    _certificate = info['certificate'] as String?;
    production = info['production'] == true;
    if (production) {
      try {
        final temporary = await getTemporaryDirectory();
        final stale = Directory('${temporary.path}/money_manager_updates');
        if (await stale.exists()) await stale.delete(recursive: true);
      } catch (_) {
        // Old private-cache files may also be cleaned by Android.
      }
      try {
        final file = await _preferences();
        if (await file.exists()) {
          final value = jsonDecode(await file.readAsString()) as Map;
          automatic = value['automatic'] != false;
          lastChecked = DateTime.tryParse('${value['lastChecked']}');
        }
      } catch (_) {
        // Settings remain usable if the saved preference is unavailable.
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<File> _preferences() async => File(
      '${(await getApplicationSupportDirectory()).path}/app_update_settings.json');

  Future<void> _persist() async {
    try {
      final file = await _preferences();
      await file.writeAsString(jsonEncode({
        'automatic': automatic,
        'lastChecked': lastChecked?.toIso8601String(),
      }));
    } catch (_) {
      // Losing a timestamp may cause one extra check on the next launch.
    }
  }

  Future<void> setAutomatic(bool value) async {
    automatic = value;
    notifyListeners();
    await _persist();
  }

  Future<void> check({bool manual = false}) async {
    if (checking || downloading || ready) return;
    checking = true;
    if (manual) status = 'Checking for updates…';
    notifyListeners();
    final client = http.Client();
    try {
      await initialize();
      if (!production) return;
      if (!manual &&
          (!automatic ||
              (lastChecked != null &&
                  DateTime.now().difference(lastChecked!) < checkInterval)))
        return;
      lastChecked = DateTime.now();
      await _persist();
      final listing = await _read(client,
          Uri.https('api.github.com', '/repos/$_repository/releases/latest'),
          limit: 256 * 1024, allowCdn: false);
      final release = jsonDecode(utf8.decode(listing)) as Map;
      final tag = release['tag_name'];
      final assets = release['assets'];
      if (release['draft'] != false ||
          release['prerelease'] != false ||
          tag is! String ||
          !RegExp(r'^v\d+\.\d+\.\d+-build\d+$').hasMatch(tag) ||
          assets is! List) {
        throw const UpdateException(
            'No approved production update is available.');
      }
      bool hasAsset(String name, {int? size}) => assets.any((value) =>
          value is Map &&
          value['name'] == name &&
          value['state'] == 'uploaded' &&
          (size == null || value['size'] == size) &&
          value['browser_download_url'] == _assetUrl(tag, name).toString());
      if (!hasAsset(_metadataName) || !hasAsset(_signatureName)) {
        throw const UpdateException(
            'This release does not include signed update metadata.');
      }
      final metadata =
          await _read(client, _assetUrl(tag, _metadataName), limit: 64 * 1024);
      final signature =
          await _read(client, _assetUrl(tag, _signatureName), limit: 4096);
      final verified = await _platform.invokeMethod<bool>('verifyMetadata', {
        'metadata': Uint8List.fromList(metadata),
        'signature': Uint8List.fromList(signature),
      });
      if (verified != true)
        throw const UpdateException(
            'Update metadata signature is incompatible or invalid.');
      final candidate = AppRelease.fromVerifiedPayload(
          jsonDecode(utf8.decode(metadata)) as Map<String, dynamic>, tag);
      if (!hasAsset(candidate.url.pathSegments.last, size: candidate.size) ||
          candidate.certificate != _certificate ||
          _sdk < candidate.minSdk) {
        throw const UpdateException(
            'The release is incompatible with this installation. Keep your installed app and data.');
      }
      available = candidate.code > currentCode ? candidate : null;
      status =
          available == null ? 'You’re up to date.' : 'An update is available.';
    } on UpdateException catch (error) {
      available = null;
      status = error.message;
    } catch (_) {
      if (manual)
        status =
            'Could not check for updates. Check your connection and retry.';
    } finally {
      client.close();
      checking = false;
      notifyListeners();
    }
  }

  void remindLater() {
    available = null;
    status = null;
    notifyListeners();
  }

  Future<void> download() async {
    final release = available;
    if (!production || release == null || downloading || checking || ready)
      return;
    downloading = true;
    ready = false;
    _cancelled = false;
    received = 0;
    status = 'Downloading update…';
    notifyListeners();
    final client = http.Client();
    _downloadClient = client;
    try {
      final cache = await getTemporaryDirectory();
      final root = Directory('${cache.path}/money_manager_updates');
      await root.create(recursive: true);
      final directory = await root.createTemp('mm_update_');
      _pendingDirectory = directory;
      final apk = File('${directory.path}/update.apk');
      final response = await _request(client, release.url, allowCdn: true);
      final output = await apk.open(mode: FileMode.write);
      var shownPercent = -1;
      try {
        await for (final chunk
            in response.stream.timeout(const Duration(seconds: 30))) {
          received += chunk.length;
          if (received > release.size)
            throw const UpdateException(
                'The APK exceeds its signed download size.');
          await output.writeFrom(chunk);
          final percent = received * 100 ~/ release.size;
          if (percent != shownPercent) {
            shownPercent = percent;
            notifyListeners();
          }
        }
        await output.flush();
      } finally {
        await output.close();
      }
      if (_cancelled) throw const UpdateException('Download cancelled.');
      status = 'Verifying update…';
      notifyListeners();
      if (received != release.size ||
          await compute(_checksum, apk.path) != release.checksum) {
        throw const UpdateException(
            'The downloaded APK did not match its signed checksum.');
      }
      await _platform.invokeMethod<void>(
          'verifyApk', _apkArguments(apk.path, release));
      if (_cancelled) throw const UpdateException('Download cancelled.');
      _pendingPath = apk.path;
      ready = true;
      status = 'Update verified and ready to install.';
    } on UpdateException catch (error) {
      status = _cancelled ? 'Download cancelled.' : error.message;
    } on PlatformException catch (error) {
      status = error.message ?? 'Android could not verify the APK.';
    } on FileSystemException {
      status = 'Could not save the update. Check available storage and retry.';
    } catch (_) {
      status = _cancelled
          ? 'Download cancelled.'
          : 'Download interrupted. Retry when connected.';
    } finally {
      if (!ready) await _discard();
      _downloadClient = null;
      client.close();
      downloading = false;
      notifyListeners();
    }
  }

  Map<String, Object> _apkArguments(String path, AppRelease release) => {
        'path': path,
        'code': release.code,
        'version': release.version,
        'checksum': release.checksum,
        'size': release.size,
        'minSdk': release.minSdk,
      };

  void cancel() {
    _cancelled = true;
    _downloadClient?.close();
  }

  Future<void> _discard() async {
    final directory = _pendingDirectory;
    _pendingDirectory = null;
    _pendingPath = null;
    try {
      await directory?.delete(recursive: true);
    } on FileSystemException {
      // Android can also remove unused files from the private cache.
    }
  }

  Future<void> install() async {
    final release = available;
    final path = _pendingPath;
    if (!ready || release == null || path == null) return;
    try {
      final permission = await _platform.invokeMethod<String>(
          'installApk', _apkArguments(path, release));
      status = permission == 'permission'
          ? 'Allow installs from Money Manager in Android settings, then tap Install again.'
          : 'Confirm the update in Android’s installer.';
    } on PlatformException catch (error) {
      ready = false;
      await _discard();
      status = error.message ?? 'Android could not verify or open the update.';
    }
    notifyListeners();
  }

  Future<List<int>> _read(http.Client client, Uri url,
      {required int limit, bool allowCdn = true}) async {
    final response = await _request(client, url, allowCdn: allowCdn);
    final bytes = <int>[];
    await for (final chunk
        in response.stream.timeout(const Duration(seconds: 20))) {
      if (bytes.length + chunk.length > limit) {
        throw const UpdateException(
            'The release response exceeded its size limit.');
      }
      bytes.addAll(chunk);
    }
    return bytes;
  }

  Future<http.StreamedResponse> _request(http.Client client, Uri initial,
      {required bool allowCdn}) async {
    var url = initial;
    for (var redirects = 0; redirects < 4; redirects++) {
      final response = await client
          .send(http.Request('GET', url)..followRedirects = false)
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) return response;
      final location = response.headers['location'];
      if ({301, 302, 303, 307, 308}.contains(response.statusCode) &&
          location != null) {
        final next = url.resolve(location);
        if (!allowCdn || !isTrustedAssetRedirect(next)) {
          throw const UpdateException(
              'The update server redirected to an unauthorized location.');
        }
        await response.stream
            .drain<void>()
            .timeout(const Duration(seconds: 10));
        url = next;
      } else {
        throw const UpdateException(
            'The production update server is unavailable.');
      }
    }
    throw const UpdateException('The update server redirected too many times.');
  }
}
