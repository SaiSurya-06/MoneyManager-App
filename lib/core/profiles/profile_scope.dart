import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'profile_foundation.dart';
import 'profile_bound_database.dart';
import '../database/database.dart';

final authorizedProfileContextProvider = Provider<AuthorizedProfileContext>((ref) {
  throw StateError('No authorized financial profile scope');
});

/// Set by the internal profile shell while a profile is unlocked. It stays
/// null in production, so the global ledger remains the only source there.
FinancialDatabaseSource? activeProfileDatabaseSource;

final financialDatabaseSourceProvider = Provider<FinancialDatabaseSource>(
    (ref) => activeProfileDatabaseSource ?? AppDatabase.instance);

/// True only inside the flagged internal profile build. Production pages read
/// this as false, so their behavior is unchanged.
final internalProfileModeProvider = Provider<bool>((ref) => false);

/// A fresh Riverpod container invalidates old financial provider state on
/// every generation change. Gate 1C-C must convert the actual providers.
class FinancialProfileScope extends StatelessWidget {
  const FinancialProfileScope({super.key, required this.authorizedContext,
    required this.manager, required this.session, required this.child,
    this.extraOverrides = const []});

  final AuthorizedProfileContext authorizedContext;
  final ProfileDatabaseManager manager;
  final ProfileSession session;
  final Widget child;
  final List<Override> extraOverrides;

  @override
  Widget build(BuildContext context) => ProviderScope(
        key: ValueKey('${authorizedContext.uuid}:${authorizedContext.generation}'),
        overrides: [
          authorizedProfileContextProvider.overrideWithValue(authorizedContext),
          financialDatabaseSourceProvider.overrideWithValue(
            ProfileBoundDatabaseSource(manager, session, authorizedContext)),
          ...extraOverrides,
        ],
        child: child,
      );
}
