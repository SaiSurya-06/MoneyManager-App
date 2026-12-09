import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/user_profile.dart';
import '../../pages/accounts/account_comparison_page.dart';
import '../../pages/accounts/accounts_page.dart';
import '../../pages/analytics/analytics_advanced_page.dart';
import '../../pages/analytics/trend_analytics_page.dart';
import '../../pages/budgets/budgets_page.dart';
import '../../pages/dashboard/dashboard_page.dart';
import '../../pages/more/monthly_reports_page.dart';
import '../../pages/more/more_page.dart';
import '../../pages/more/user_guide_page.dart';
import '../../pages/settings/settings_page.dart';
import '../../pages/transactions/transactions_page.dart';
import '../../providers/auth_provider.dart';
import '../../widgets/navigation/dashboard_exit_guard.dart';
import '../../widgets/navigation/scaffold_with_bottom_nav_bar.dart';
import '../theme/app_theme.dart';
import 'profile_foundation.dart';

/// Authenticated adapter for one authorized UUID profile.
///
/// The adapter reads no legacy `user_profile` row and starts no legacy load.
/// Settings changes update the registry metadata, not the shared ledger.
class InternalProfileAuthNotifier extends AuthNotifier {
  InternalProfileAuthNotifier({
    required this.registry,
    required this.uuid,
    required UserProfile profile,
    this.onLock,
  }) : super(loadProfile: false) {
    state = AuthState(
      status: AuthStatus.authenticated,
      profile: profile,
      profiles: [profile],
    );
  }

  final ProfileRegistry registry;
  final String uuid;
  final VoidCallback? onLock;

  @override
  Future<void> checkProfile() async {}

  @override
  Future<bool> verifyPin(String pin, {bool authenticateSession = true}) async =>
      false;

  @override
  Future<bool> authenticateBiometrically() async => false;

  @override
  Future<bool> setupPin(String name, String currency, String pin) async =>
      false;

  @override
  void logout() {
    state = state.copyWith(status: AuthStatus.unauthenticated);
    onLock?.call();
  }

  @override
  void showSelector() => logout();

  @override
  Future<void> updateProfile(UserProfile updatedProfile) async {
    state = state.copyWith(profile: updatedProfile, profiles: [updatedProfile]);
    final name = updatedProfile.name.trim();
    if (name.isNotEmpty) {
      await registry.updateMetadata(uuid,
          name: name, currency: updatedProfile.preferredCurrency);
    }
  }
}

/// The functional internal financial interface for one authorized profile.
///
/// The production [MoneyManagerApp] router is not used. This router has no
/// login, provider-selection, Partner Sharing or AI route. Production routing
/// and `independentFinancialProfilesEnabled` stay unchanged.
class InternalProfileFinancialApp extends ConsumerStatefulWidget {
  const InternalProfileFinancialApp({
    super.key,
    required this.profile,
    required this.uuid,
    required this.onLock,
    required this.onSwitch,
  });

  final RegistryProfile profile;
  final String uuid;
  final VoidCallback onLock;
  final VoidCallback onSwitch;

  @override
  ConsumerState<InternalProfileFinancialApp> createState() =>
      _InternalProfileFinancialAppState();
}

class _InternalProfileFinancialAppState
    extends ConsumerState<InternalProfileFinancialApp> {
  final _rootNavigatorKey = GlobalKey<NavigatorState>();
  final _shellNavigatorKey = GlobalKey<NavigatorState>();
  late final GoRouter _router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/dashboard',
    routes: [
      GoRoute(
        path: '/analytics',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const TrendAnalyticsPage(),
      ),
      GoRoute(
        path: '/analytics-advanced',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AnalyticsAdvancedPage(),
      ),
      GoRoute(
        path: '/user-guide',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const UserGuidePage(),
      ),
      GoRoute(
        path: '/account-comparison',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AccountComparisonPage(),
      ),
      GoRoute(
        path: '/budget-blueprint',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const BudgetsPage(),
      ),
      GoRoute(
        path: '/monthly-reports',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const MonthlyReportsPage(),
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => DashboardExitGuard(
          atDashboard: state.uri.path == '/dashboard',
          isAuthenticated: () =>
              mounted &&
              ref.read(authProvider).status == AuthStatus.authenticated,
          child: ScaffoldWithBottomNavBar(child: child),
        ),
        routes: [
          GoRoute(
            path: '/dashboard',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const DashboardPage(),
            ),
          ),
          GoRoute(
            path: '/transactions',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const TransactionsPage(),
            ),
          ),
          GoRoute(
            path: '/accounts',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const AccountsPage(),
            ),
          ),
          GoRoute(
            path: '/budgets',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const BudgetsPage(),
            ),
          ),
          GoRoute(
            path: '/partners',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const MorePage(),
            ),
          ),
          GoRoute(
            path: '/settings',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const SettingsPage(),
            ),
          ),
        ],
      ),
    ],
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authProvider);
    final themeMode =
        authState.profile?.themePreference == 'light' ? ThemeMode.light : ThemeMode.dark;
    return MaterialApp.router(
      title: 'Money Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      routerConfig: _router,
      builder: (context, child) => Column(
        children: [
          InternalProfileBanner(
            profileName: authState.profile?.name ?? widget.profile.name,
            onLock: widget.onLock,
            onSwitch: widget.onSwitch,
          ),
          Expanded(child: child ?? const SizedBox.shrink()),
        ],
      ),
    );
  }
}

class InternalProfileBanner extends StatelessWidget {
  const InternalProfileBanner({
    super.key,
    required this.profileName,
    required this.onLock,
    required this.onSwitch,
  });

  final String profileName;
  final VoidCallback onLock;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: isDark ? const Color(0xFF141420) : const Color(0xFFF8F9FA),
      child: SafeArea(
        bottom: false,
        child: Container(
          key: const Key('internal-profile-banner'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isDark ? Colors.white12 : Colors.black12,
                width: 0.5,
              ),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.person_outline, size: 16, color: Color(0xFFD4AF37)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Profile: $profileName',
                  key: const Key('active-profile-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              TextButton(
                key: const Key('switch-profile-button'),
                onPressed: onSwitch,
                child: const Text('Switch', style: TextStyle(fontSize: 12)),
              ),
              TextButton(
                key: const Key('lock-profile-button'),
                onPressed: onLock,
                child: const Text('Lock', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
