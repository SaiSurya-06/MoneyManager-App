import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/providers/auth_provider.dart';
import 'package:money_manager/widgets/common/unlock_reveal.dart';

import 'ledger_widget_support.dart';

class _Auth extends TestAuth {
  void show(AuthStatus status) => state = state.copyWith(status: status);
}

void main() {
  final cover = find.byKey(const ValueKey('unlock-reveal'));

  Future<_Auth> open(WidgetTester tester, {bool reducedMotion = false}) async {
    final auth = _Auth();
    await tester.pumpWidget(ProviderScope(
      overrides: [authProvider.overrideWith((_) => auth)],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reducedMotion),
          child: const UnlockReveal(child: Scaffold(body: Text('dashboard'))),
        ),
      ),
    ));
    auth.show(AuthStatus.unauthenticated);
    await tester.pump();
    return auth;
  }

  testWidgets('an unlock plays once, then leaves nothing over the app', (tester) async {
    final auth = await open(tester);
    expect(cover, findsNothing);
    auth.show(AuthStatus.authenticated);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(cover, findsOneWidget);
    await tester.pumpAndSettle();
    expect(cover, findsNothing);
    expect(find.text('dashboard'), findsOneWidget);
  });

  testWidgets('reduced motion goes straight to the app', (tester) async {
    final auth = await open(tester, reducedMotion: true);
    auth.show(AuthStatus.authenticated);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(cover, findsNothing);
  });
}
