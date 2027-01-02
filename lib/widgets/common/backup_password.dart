import 'package:flutter/material.dart';

import '../../core/backup/backup_key.dart';
import '../../core/backup/backup_key_store.dart';
import '../../core/backup/backup_service.dart';
import '../../core/backup/drive_backup.dart';
import '../../core/utils/app_logger.dart';
import 'toast_notification.dart';

/// Lets the user choose the password that encrypts what is on Google Drive. Gives what the backup
/// with it did, or null when the user does not want to now.
Future<DriveOutcome?> chooseBackupPassword(BuildContext context) async {
  DriveOutcome? outcome;
  await showDialog<bool>(
    context: context,
    builder: (_) => BackupPasswordDialog(
      title: 'Backup password',
      message: 'Your Google Drive backup is encrypted with this password. A new phone asks for it.\n\n'
          'Write it down and keep it somewhere safe. If you lose this phone and forget the password, '
          'nobody can open the backup.\n\n'
          'On this phone you can set a new one at any time.',
      action: 'Save',
      choosing: true,
      onSubmit: (password) async {
        outcome = await DriveBackup.instance.setPassword(password);
        return null;
      },
    ),
  );
  return outcome;
}

/// Asks for the password of the newest backup, or of the file [name] on Drive.
Future<bool> askBackupPassword(BuildContext context, {String? name}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => BackupPasswordDialog(
        title: 'Enter your backup password',
        message: 'This backup is encrypted. Enter the password that was set on the phone that stored it.\n\n'
            'If you forgot it and still have that phone, set a new password there in Settings, '
            'Google Drive Connection.',
        action: 'Open',
        onSubmit: (password) async => switch (await DriveBackup.instance.unlock(password, name: name)) {
          true => null,
          false => 'This password does not open the backup.',
          null => 'Could not read the backup. Check your internet connection and try again.',
        },
      ),
    ) ==
    true;

/// Runs [restore] and asks for the password when the backup needs one. Null when the user stops there.
Future<RestoreResult?> restoreWithPassword(BuildContext context, Future<RestoreResult> Function() restore,
    {String? name}) async {
  try {
    return await restore();
  } on BackupLockedException {
    if (!context.mounted || !await askBackupPassword(context, name: name)) return null;
    return restore();
  }
}

/// Before a file goes to Drive: true when there is a password, or the user sets one now.
Future<bool> ensureBackupPassword(BuildContext context) async {
  try {
    if (await BackupKeyStore.load() != null) return true;
  } catch (e) {
    AppLogger.w('Backup password not read (${e.runtimeType})', tag: 'DriveBackup');
    return false;
  }
  if (!context.mounted || await chooseBackupPassword(context) == null) return false;
  return await BackupKeyStore.load() != null;
}

/// Says that the new password is used, or will be.
void tellPasswordSet(BuildContext context, DriveOutcome outcome) => switch (outcome) {
      DriveOutcome.uploaded =>
        ToastNotification.show(context, 'Your Google Drive backup is now encrypted with your password.'),
      DriveOutcome.failed => ToastNotification.show(
          context, 'Could not reach Google Drive. The password is used from the next backup on.',
          isError: true),
      _ => ToastNotification.show(context, 'The password is set. It is used from the next backup on.'),
    };

/// Stays open until [onSubmit] gives no error text. [choosing]: a new password, typed twice.
class BackupPasswordDialog extends StatefulWidget {
  const BackupPasswordDialog({
    super.key,
    required this.title,
    required this.message,
    required this.action,
    required this.onSubmit,
    this.choosing = false,
  });

  final String title, message, action;
  final bool choosing;
  final Future<String?> Function(String password) onSubmit;

  @override
  State<BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<BackupPasswordDialog> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final password = _password.text;
    final problem = password.isEmpty
        ? 'Enter the password.'
        : !widget.choosing
            ? null
            : backupPasswordProblem(password) ??
                (password != _repeat.text ? 'The two passwords are not the same.' : null);
    setState(() {
      _error = problem;
      _busy = problem == null;
    });
    if (problem != null) return;
    final error = await widget.onSubmit(password);
    if (!mounted) return;
    if (error == null) return Navigator.pop(context, true);
    setState(() {
      _error = error;
      _busy = false;
    });
  }

  Widget _field(TextEditingController controller, String label, {String? error, String? help, Widget? suffix}) =>
      TextField(
        controller: controller,
        obscureText: _hidden,
        enabled: !_busy,
        autocorrect: false,
        enableSuggestions: false,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
            labelText: label, helperText: help, helperMaxLines: 3, errorText: error, errorMaxLines: 3, suffixIcon: suffix),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy, // the work goes on, so its result has to be seen
        child: AlertDialog(
          scrollable: true,
          title: Text(widget.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.message),
              const SizedBox(height: 16),
              _field(
                _password,
                'Password',
                error: _error,
                help: widget.choosing ? 'At least 10 characters, for example a few words.' : null,
                suffix: IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
              ),
              if (widget.choosing) ...[
                const SizedBox(height: 12),
                _field(_repeat, 'Repeat password'),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Not now')),
            ElevatedButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Please wait…' : widget.action)),
          ],
        ),
      );
}
