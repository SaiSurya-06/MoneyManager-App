import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

String snapshotChecksum(String payload) =>
    sha256.convert(ascii.encode(payload)).toString();

class SnapshotTransport {
  SnapshotTransport(this.endpoint, this.room, String password)
      : _token = Hmac(sha256, utf8.encode(password))
            .convert(utf8.encode('money-manager:snapshot-v3:$room'))
            .toString();

  static const chunkSize = 32000;
  static const maxPayloadSize = 4096000;
  final Uri endpoint;
  final String room;
  final String _token;

  Future<void> upload(String slot, String payload,
      void Function(String, double) progress) async {
    if (payload.isEmpty || payload.length > maxPayloadSize) {
      throw const FormatException(
          'The partner snapshot exceeds the server size limit.');
    }
    final random = Random.secure();
    final id = List.generate(
            16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
        .join();
    final checksum = snapshotChecksum(payload);
    final started = DateTime.now().millisecondsSinceEpoch;
    final count = (payload.length + chunkSize - 1) ~/ chunkSize;
    await _call(slot, 'begin', {
      'id': id,
      'length': payload.length,
      'checksum': checksum,
      'count': count,
      'started': started,
    }, {
      'ok'
    });
    // Sequential requests cap concurrency at one per sender.
    for (var part = 0; part < count; part++) {
      final start = part * chunkSize;
      progress(
          'Uploading chunk ${part + 1} of $count', (part + 1) / count * 0.5);
      final ack = await _call(slot, 'chunk', {
        'id': id,
        'index': part,
        'data':
            payload.substring(start, min(start + chunkSize, payload.length)),
      }, {
        'ok'
      });
      if (ack['index'] != part)
        throw const FormatException('The server acknowledged the wrong chunk.');
    }
    progress('Verifying uploaded data…', 0.55);
    final reply = await _call(slot, 'complete', {'id': id}, {'ready'});
    if (reply['checksum'] != checksum) {
      throw const FormatException(
          'The server did not confirm the snapshot checksum.');
    }
  }

  Future<String?> download(String slot) async {
    final reply = await _call(slot, 'download', const {}, {'ready', 'missing'});
    if (reply['status'] == 'missing') return null;
    final manifest = reply['manifest'];
    final payload = reply['payload'];
    if (manifest is! Map ||
        payload is! String ||
        payload.isEmpty ||
        payload.length > maxPayloadSize ||
        manifest['protocol'] != 3 ||
        manifest['room'] != room ||
        manifest['slot'] != slot ||
        manifest['length'] != payload.length ||
        manifest['count'] != (payload.length + chunkSize - 1) ~/ chunkSize ||
        !RegExp(r'^[a-f0-9]{32}$').hasMatch('${manifest['id']}') ||
        manifest['created'] is! int ||
        !RegExp(r'^[A-Za-z0-9_-]+={0,2}$').hasMatch(payload) ||
        manifest['checksum'] != snapshotChecksum(payload)) {
      throw const FormatException(
          'The downloaded snapshot failed its integrity check. Ask your partner to sync again.');
    }
    return payload;
  }

  Future<Map<String, dynamic>> _call(String slot, String operation,
      Map<String, Object> fields, Set<String> success) async {
    final uri = endpoint.replace(queryParameters: {
      ...endpoint.queryParameters,
      'action': 'snapshot_v3',
    });
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final raw = await postSnapshot(
            uri,
            jsonEncode({
              ...fields,
              'protocol': 3,
              'operation': operation,
              'room': room,
              'slot': slot,
              'token': _token,
            }));
        final Object? reply;
        try {
          reply = jsonDecode(raw);
        } on FormatException {
          throw const FormatException('Unexpected response. Deploy the current partner Apps Script and retry.');
        }
        if (reply is! Map<String, dynamic>) {
          throw const FormatException(
              'Unexpected response from the partner deployment.');
        }
        final status = reply['status'];
        if (success.contains(status)) return reply;
        if (status != 'busy') {
          throw FormatException(switch (status) {
            'denied' =>
              'Room authorization failed. Check that you are using the correct invitation.',
            'expired' ||
            'incomplete' =>
              'Upload incomplete or expired. Retry sync to start a new upload.',
            'conflict' => 'Another upload replaced this session. Retry sync.',
            'corrupt' =>
              'The server rejected the snapshot checksum. Retry sync.',
            _ =>
              'Partner protocol rejected the request. Confirm that the current Apps Script is deployed.',
          });
        }
      } on TimeoutException {
        // Retrying the same session and chunk is idempotent.
      } on http.ClientException {
        // Connection interruptions are retryable.
      }
      if (attempt < 2)
        await Future<void>.delayed(Duration(seconds: 1 << attempt));
    }
    throw StateError(
        'Partner server is unavailable. Retry sync when connected.');
  }
}

Future<String> postSnapshot(Uri uri, String payload) async {
  final client = http.Client();
  try {
    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..headers['content-type'] = 'text/plain; charset=utf-8'
      ..body = payload;
    var response =
        await client.send(request).timeout(const Duration(seconds: 60));
    if (response.statusCode == 302 || response.statusCode == 303) {
      final location = response.headers['location'];
      final redirect = location == null ? null : uri.resolve(location);
      if (uri.host != 'script.google.com' ||
          redirect == null ||
          redirect.scheme != 'https' ||
          redirect.host != 'script.googleusercontent.com' ||
          redirect.userInfo.isNotEmpty ||
          redirect.port != 443) {
        throw const FormatException(
            'Unexpected redirect from the partner server.');
      }
      await response.stream.drain<void>().timeout(const Duration(seconds: 15));
      response = await client
          .send(http.Request('GET', redirect)..followRedirects = false)
          .timeout(const Duration(seconds: 30));
    }
    if (response.statusCode == 429 || response.statusCode >= 500) {
      throw http.ClientException('Partner server temporarily unavailable');
    }
    if (response.statusCode != 200) {
      throw const FormatException('Partner server rejected the request.');
    }
    // A snapshot response can include a JSON envelope around the entire payload.
    final bytes = <int>[];
    await for (final chunk
        in response.stream.timeout(const Duration(seconds: 30))) {
      if (bytes.length + chunk.length >
          SnapshotTransport.maxPayloadSize + 4096) {
        throw const FormatException(
            'Partner server response exceeds the size limit.');
      }
      bytes.addAll(chunk);
    }
    return utf8.decode(bytes).trim();
  } finally {
    client.close();
  }
}
