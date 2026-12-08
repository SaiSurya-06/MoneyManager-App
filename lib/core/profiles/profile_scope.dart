import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'profile_foundation.dart';

final authorizedProfileContextProvider = Provider<AuthorizedProfileContext>((ref) {
  throw StateError('No authorized financial profile scope');
});

/// A fresh Riverpod container invalidates old financial provider state on
/// every generation change. Gate 1C-C must convert the actual providers.
class FinancialProfileScope extends StatelessWidget {
  const FinancialProfileScope({super.key, required this.context, required this.child});

  final AuthorizedProfileContext context;
  final Widget child;

  @override
  Widget build(BuildContext widgetContext) => ProviderScope(
        key: ValueKey('${context.uuid}:${context.generation}'),
        overrides: [authorizedProfileContextProvider.overrideWithValue(context)],
        child: child,
      );
}
