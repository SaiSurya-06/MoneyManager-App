import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backup/drive_backup.dart';
import '../../../providers/partner_sync_provider.dart';
import '../../../widgets/common/backup_password.dart';
import '../../../widgets/common/toast_notification.dart';

/// Connects this phone to the partner whose connection is on the user's Google Drive, and asks for
/// the backup password when it is needed.
Future<void> loadPartnerFromDrive(BuildContext context) async {
  final container = ProviderScope.containerOf(context, listen: false);
  var result = await DriveBackup.instance.loadPartner();
  if (result == PartnerLoad.locked) {
    if (!context.mounted || !await askBackupPassword(context, name: DriveBackup.partnerFile)) return;
    result = await DriveBackup.instance.loadPartner();
  }
  if (result == PartnerLoad.connected) container.invalidate(partnerSyncProvider);
  if (context.mounted) _tell(context, result);
}

/// After a restore, which brings the partner connection along. Says so, or why it did not.
Future<void> tellPartnerRestored(BuildContext context) async {
  final result = DriveBackup.instance.takePartner();
  if (result == PartnerLoad.locked) return loadPartnerFromDrive(context);
  if (result != null) _tell(context, result);
}

void _tell(BuildContext context, PartnerLoad result) => ToastNotification.show(
      context,
      switch (result) {
        PartnerLoad.connected => 'Your partner is connected. Open Partner Sharing and tap Sync.',
        PartnerLoad.nothingSaved => 'There is no partner connection on this Google Drive.',
        PartnerLoad.locked || PartnerLoad.failed =>
          'Could not load your partner connection from Google Drive. Check your internet connection, then try '
              'again in Partner Sharing, Join with Code.',
      },
      isError: result != PartnerLoad.connected,
    );
