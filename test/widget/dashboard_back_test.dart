import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:money_manager/widgets/navigation/dashboard_exit_guard.dart';

void main() {
  testWidgets('Back pops shell pages and overlays before Dashboard exit',
      (tester) async {
    var exitCount = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemNavigator.pop') exitCount++;
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final router = GoRouter(
      initialLocation: '/dashboard',
      routes: [
        GoRoute(
          path: '/detail',
          builder: (_, __) => const Scaffold(body: Text('Transaction details')),
        ),
        ShellRoute(
          builder: (_, state, child) => DashboardExitGuard(
            atDashboard: state.uri.path == '/dashboard',
            isAuthenticated: () => true,
            child: child,
          ),
          routes: [
            GoRoute(
              path: '/dashboard',
              builder: (context, _) => Scaffold(
                body: TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    builder: (_) => const Text('Open sheet'),
                  ),
                  child: const Text('Dashboard'),
                ),
              ),
            ),
            for (final route in ['accounts', 'ledger', 'money-map', 'more'])
              GoRoute(
                path: '/$route',
                builder: (_, __) => Scaffold(body: Text(route)),
              ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      theme: ThemeData(platform: TargetPlatform.android),
      routerConfig: router,
    ));
    await tester.pumpAndSettle();

    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    for (final destination in ['/accounts', '/ledger', '/money-map', '/more']) {
      router.go(destination);
      await tester.pumpAndSettle();
    }
    await back();
    expect(find.text('Dashboard'), findsOneWidget);

    router.go('/ledger');
    await tester.pumpAndSettle();
    router.push<void>('/detail');
    await tester.pumpAndSettle();
    await back();
    expect(find.text('ledger'), findsOneWidget);
    await back();
    expect(find.text('Dashboard'), findsOneWidget);

    await tester.tap(find.text('Dashboard'));
    await tester.pumpAndSettle();
    expect(find.text('Open sheet'), findsOneWidget);
    await back();
    expect(find.text('Open sheet'), findsNothing);

    final confirmation = find.text('Do you want to exit the app?');
    expect(confirmation, findsNothing);
    await back();
    expect(confirmation, findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();
    expect(confirmation, findsNothing);
    expect(exitCount, 0);
    await back();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(exitCount, 1);
  });
}
