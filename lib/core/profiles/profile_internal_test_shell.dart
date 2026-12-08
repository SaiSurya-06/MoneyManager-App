import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../providers/accounts_provider.dart';
import '../../providers/budgets_provider.dart';
import '../../providers/categories_provider.dart';
import '../../providers/transactions_provider.dart';
import 'migration_pending_view.dart';
import 'profile_foundation.dart';
import 'profile_pin_authenticator.dart';
import 'profile_scope.dart';

/// Test-only surface. The production router does not construct this widget.
/// Backup, Partner Sharing, PDF, widget and notification actions are absent.
class ProfileInternalTestShell extends StatefulWidget {
  const ProfileInternalTestShell(
      {super.key,
      required this.registry,
      required this.session,
      required this.manager,
      required this.uuidPins,
      this.financialBody});

  final ProfileRegistry registry;
  final ProfileSession session;
  final ProfileDatabaseManager manager;
  final UuidProfilePinAuthenticator uuidPins;
  final Widget? financialBody;

  @override
  State<ProfileInternalTestShell> createState() =>
      _ProfileInternalTestShellState();
}

class _ProfileInternalTestShellState extends State<ProfileInternalTestShell>
    with WidgetsBindingObserver {
  final _name = TextEditingController();
  final _pin = TextEditingController();
  List<RegistryProfile> _profiles = const [];
  AuthorizedProfileContext? _context;
  RegistryProfile? _selected;
  String? _error;
  Timer? _idleTimer;
  int _requestGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_maskWidget());
    unawaited(_loadProfiles());
    _idleTimer =
        Timer.periodic(const Duration(seconds: 1), (_) => _checkExpiry());
  }

  Future<void> _maskWidget() async {
    try {
      await HomeWidget.saveWidgetData<bool>('financial_profile_locked', true);
      await HomeWidget.updateWidget(
          name: 'MoneyWidgetProvider', androidName: 'MoneyWidgetProvider');
    } catch (_) {
      // The widget plugin is absent in unit tests and some platforms.
    }
  }

  Future<void> _loadProfiles() async {
    final profiles = await widget.registry.list();
    if (mounted) setState(() => _profiles = profiles);
  }

  void _checkExpiry() {
    final context = _context;
    if (context != null && !widget.session.isCurrent(context)) {
      setState(() => _context = null);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _hideAndLock(background: true);
    }
  }

  void _hideAndLock({bool background = false}) {
    unawaited(_maskWidget());
    _requestGeneration++;
    setState(() => _context = null);
    if (background) {
      widget.session.onBackground();
    } else {
      widget.session.logout();
    }
  }

  Future<void> _create() async {
    final request = ++_requestGeneration;
    try {
      final profile = await widget.registry.createEmpty(_name.text, 'INR');
      await widget.uuidPins.enroll(profile.uuid, _pin.text);
      if (!mounted || request != _requestGeneration) return;
      _name.clear();
      _pin.clear();
      await _loadProfiles();
      if (mounted) setState(() => _selected = profile);
    } catch (error) {
      if (mounted && request == _requestGeneration) {
        setState(() => _error = error.toString());
      }
    }
  }

  Future<void> _unlock(RegistryProfile profile) async {
    _hideAndLock();
    final request = _requestGeneration;
    setState(() {
      _selected = profile;
      _error = null;
    });
    try {
      final context =
          await widget.session.unlockWithPin(profile.uuid, _pin.text);
      _pin.clear();
      if (!mounted ||
          request != _requestGeneration ||
          !widget.session.isCurrent(context)) return;
      setState(() => _context = context);
    } catch (error) {
      if (mounted && request == _requestGeneration) {
        setState(() => _error = error.toString());
      }
    }
  }

  Future<void> _biometric() async {
    final selected = _selected;
    if (selected == null) return;
    final request = _requestGeneration;
    try {
      final context = await widget.session.reunlockWithBiometric(selected.uuid);
      if (!mounted ||
          request != _requestGeneration ||
          !widget.session.isCurrent(context)) return;
      setState(() => _context = context);
    } catch (error) {
      if (mounted && request == _requestGeneration) {
        setState(() => _error = error.toString());
      }
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _requestGeneration++;
    widget.session.logout();
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authorized = _context;
    final selected = _selected;
    if (authorized != null && widget.session.isCurrent(authorized)) {
      return FinancialProfileScope(
        authorizedContext: authorized,
        manager: widget.manager,
        session: widget.session,
        child: MaterialApp(
            home: Scaffold(
          appBar: AppBar(title: Text(selected?.name ?? 'Profile'), actions: [
            TextButton(onPressed: _hideAndLock, child: const Text('Lock')),
          ]),
          body: widget.financialBody ??
              _ProfileSummary(onActivity: () {
                if (widget.session.isCurrent(authorized)) {
                  widget.session.recordActivity(authorized);
                }
              }),
        )),
      );
    }
    if (selected?.ledgerState == ProfileLedgerState.migrationPending &&
        _error?.contains('migration pending') == true) {
      return MaterialApp(
          home: MigrationPendingView(
        profileName: selected!.name,
        onRecovery: () => setState(() => _error = null),
      ));
    }
    return MaterialApp(
        home: Scaffold(
      appBar: AppBar(title: const Text('Independent profiles — internal test')),
      body: ListView(children: [
        for (final profile in _profiles)
          ListTile(
              title: Text(profile.name),
              subtitle: Text(profile.ledgerState.name),
              onTap: () {
                _hideAndLock();
                setState(() => _selected = profile);
              }),
        TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'New profile name')),
        TextField(
            controller: _pin,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Destination PIN')),
        if (_error != null) Text(_error!, key: const Key('profile-error')),
        TextButton(
            onPressed: _create, child: const Text('Create empty profile')),
        if (selected != null)
          TextButton(
              onPressed: () => _unlock(selected),
              child: Text('Unlock ${selected.name}')),
        if (selected != null)
          TextButton(
              onPressed: _biometric,
              child: const Text('Re-unlock with biometrics')),
      ]),
    ));
  }
}

class _ProfileSummary extends ConsumerWidget {
  const _ProfileSummary({required this.onActivity});
  final VoidCallback onActivity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final transactions = ref.watch(transactionsProvider);
    final categories = ref.watch(categoriesProvider);
    final budgets = ref.watch(budgetsProvider);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onActivity(),
      child: ListView(children: [
        const Text('Internal isolated financial summary'),
        Text('Accounts: ${accounts.accounts.length}'),
        Text('Transactions: ${transactions.transactions.length}'),
        Text('Categories: ${categories.categories.length}'),
        Text('Budgets: ${budgets.budgets.length}'),
      ]),
    );
  }
}
