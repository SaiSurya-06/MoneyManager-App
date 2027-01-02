import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/utils/app_logger.dart';
import '../../../core/utils/share_code_encoder.dart';
import '../../../providers/partner_sync_provider.dart';
import '../../../widgets/common/notice.dart';

/// What an invitation code would connect this phone to, read without any
/// network call so the user can decide before anything is sent.
class InviteDisclosure {
  const InviteDisclosure({required this.host, required this.secure});

  final String host;
  final bool secure;

  /// Null when the code cannot be read or names no usable server address.
  static InviteDisclosure? from(String code) {
    try {
      final url = ShareCodeEncoder.decode(code)['url'];
      final uri = url is String ? Uri.tryParse(url) : null;
      if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return null;
      return InviteDisclosure(host: uri.host, secure: uri.scheme == 'https');
    } catch (_) {
      return null;
    }
  }
}

/// Asks before joining. Nothing is uploaded until the user answers yes.
Future<bool> confirmJoin(BuildContext context, InviteDisclosure disclosure) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Join this room?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Server', style: Theme.of(dialogContext).textTheme.labelMedium),
            const SizedBox(height: 4),
            SelectableText(
              disclosure.host,
              key: const ValueKey('join-consent-host'),
              style: Theme.of(dialogContext).textTheme.titleMedium,
            ),
            if (!disclosure.secure) ...[
              const SizedBox(height: 16),
              const Notice(
                icon: Icons.warning_amber_rounded,
                child: Text('This server does not use a secure connection.'),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'Joining sends your name, your currency, the accounts you have '
              'marked as shared, and the transactions on them that are not '
              'private to this server, and your partner can read them. '
              'While connected, accounts you add are shared too, unless you '
              'switch that off. '
              'Join only if you know the person who gave you this code and '
              'trust the server.',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Join and share'),
        ),
      ],
    ),
  );
  return answer == true;
}

const _defaultShareKey = 'partner_share_default';

/// What the user answered for the partner in [room]. Null when not asked yet.
Future<bool?> _defaultShareAnswer(String room) async {
  try {
    final saved = await const FlutterSecureStorage().read(key: _defaultShareKey);
    return saved == 'share:$room' ? true : saved == 'private:$room' ? false : null;
  } catch (e) {
    AppLogger.w('Sharing answer not read (${e.runtimeType})', tag: 'PartnerSync');
    return null;
  }
}

final _defaultShareProvider =
    FutureProvider.autoDispose.family<bool?, String>((ref, room) => _defaultShareAnswer(room));

/// How "Share with partner" starts on a new account: on while a partner is connected, unless the
/// user answered "Keep private" for this partner.
bool watchDefaultShare(WidgetRef ref) {
  final (connected, room) = ref.watch(partnerSyncProvider.select((s) => (s.isConnected, s.roomCode)));
  return connected && (ref.watch(_defaultShareProvider(room)).valueOrNull ?? true);
}

/// Whether to share a new account when the user did not touch its switch. Asked once for each
/// partner, then the answer is used. Null when the user went back.
Future<bool?> confirmDefaultShare(BuildContext context, PartnerSyncState partner) async {
  final answered = await _defaultShareAnswer(partner.roomCode);
  if (answered != null) return answered;
  if (!context.mounted) return null;
  final share = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Share this account?'),
      content: const Text(
        'You are connected to a partner. If you share this account, they can see it, '
        'its balance and its transactions after your next sync.\n\n'
        'Your answer is also used for accounts you add later. '
        'You can change "Share with partner" for any account.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Keep private'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Share'),
        ),
      ],
    ),
  );
  if (share == null) return null;
  try {
    await const FlutterSecureStorage()
        .write(key: _defaultShareKey, value: '${share ? 'share' : 'private'}:${partner.roomCode}');
  } catch (e) {
    AppLogger.w('Sharing answer not saved (${e.runtimeType})', tag: 'PartnerSync');
  }
  return share;
}

/// Lets a scanner report only its first reading. A camera keeps detecting the
/// same code, and each later reading would otherwise pop one more screen.
class FirstScan {
  bool _taken = false;

  String? take(Iterable<String?> values) {
    if (_taken) return null;
    for (final value in values) {
      if (value != null && value.isNotEmpty) {
        _taken = true;
        return value;
      }
    }
    return null;
  }
}
