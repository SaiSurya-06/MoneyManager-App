import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backup/drive_backup.dart';
import '../../pages/partners/widgets/partner_drive.dart';
import '../../providers/restored_ledger.dart';
import 'backup_password.dart';
import 'toast_notification.dart';

/// Says what a Drive backup did, and asks when another phone stored newer data.
/// [quiet]: the app started it, so only what needs the user is shown.
Future<void> showDriveOutcome(BuildContext context, DriveOutcome outcome, {bool quiet = false}) async {
  final container = ProviderScope.containerOf(context, listen: false);
  switch (outcome) {
    case DriveOutcome.restored:
      reloadRestoredLedger(container);
      ToastNotification.show(context, 'Your data from Google Drive is on this phone. Daily backup is on.');
      await tellPartnerRestored(context);
    case DriveOutcome.locked:
      if (!await askBackupPassword(context)) return;
      final next = await DriveBackup.instance.continueConnecting();
      if (context.mounted) await showDriveOutcome(context, next, quiet: quiet);
      return;
    case DriveOutcome.newerOnDrive:
      // A password question now could be taken for the one of the other phone's backup.
      return _askWhichData(context, container);
    case DriveOutcome.uploaded when !quiet:
      ToastNotification.show(context, 'Backed up to Google Drive. Daily backup is on.');
    case DriveOutcome.nothing when !quiet:
      ToastNotification.show(context, 'Daily backup is on. There is nothing to back up yet.');
    case DriveOutcome.failed when !quiet:
      ToastNotification.show(
          context, 'Could not reach Google Drive. Check your internet connection and try again.', isError: true);
    default:
  }
  // A failed try says enough for now.
  if (outcome == DriveOutcome.failed || !context.mounted) return;
  // The user who just connected is always asked, and otherwise once each time the app is started.
  final ask = DriveBackup.instance.takePasswordQuestion() || (outcome == DriveOutcome.passwordToSet && !quiet);
  if (!ask) return;
  final done = await chooseBackupPassword(context);
  if (!context.mounted) return;
  if (done == DriveOutcome.newerOnDrive) return showDriveOutcome(context, done!);
  if (done != null) {
    tellPasswordSet(context, done);
  } else if (outcome == DriveOutcome.passwordToSet) {
    ToastNotification.show(context, 'Nothing is backed up until you set a backup password.', isError: true);
  }
}

Future<void> _askWhichData(BuildContext context, ProviderContainer container) async {
  final load = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Newer data on Google Drive'),
      content: const Text(
        'Another phone stored a backup that this phone has not loaded.\n\n'
        'Load it to continue with that data. It replaces the data on this phone; you can undo this in '
        'Settings, Restore Database.\n\n'
        'Or keep the data of this phone. It becomes the newest backup.\n\n'
        'Until you choose, this phone is not backed up.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep this phone')),
        ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Load from Drive')),
      ],
    ),
  );
  if (load == null || !context.mounted) return;
  ToastNotification.show(context, load ? 'Loading your data from Google Drive...' : 'Backing up this phone...');
  if (!load) {
    final outcome = await DriveBackup.instance.keepThisPhone();
    if (context.mounted) await showDriveOutcome(context, outcome);
    return;
  }
  final result = await restoreWithPassword(context, DriveBackup.instance.restoreNewest);
  if (result == null) return;
  if (result.success) reloadRestoredLedger(container);
  if (!context.mounted) return;
  ToastNotification.show(
    context,
    result.success
        ? 'Loaded ${result.restoredAccounts} accounts and ${result.restoredTransactions} transactions from Google Drive.'
        : result.errorMessage ?? 'Could not load the backup from Google Drive. Your data is unchanged.',
    isError: !result.success,
  );
  if (result.success) await tellPartnerRestored(context);
}
