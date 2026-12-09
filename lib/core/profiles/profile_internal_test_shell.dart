import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/database/database.dart';
import '../../models/user_profile.dart';
import '../../providers/auth_provider.dart';
import 'internal_profile_financial_app.dart';
import 'profile_bound_database.dart';
import 'migration_pending_view.dart';
import 'profile_foundation.dart';
import 'profile_pin_authenticator.dart';
import 'profile_scope.dart';

/// Test-only surface. The production router does not construct this widget.
/// Backup, Partner Sharing, PDF, widget and notification actions are absent.
class ProfileInternalTestShell extends ConsumerStatefulWidget {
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
  ConsumerState<ProfileInternalTestShell> createState() =>
      _ProfileInternalTestShellState();
}

class _ProfileInternalTestShellState
    extends ConsumerState<ProfileInternalTestShell> with WidgetsBindingObserver {
  ProviderContainer? _container;
  int _surfaceEpoch = 0;
  final _name = TextEditingController();
  final _newPin = TextEditingController();
  final _destinationPin = TextEditingController();
  List<RegistryProfile> _profiles = const [];
  AuthorizedProfileContext? _context;
  AuthorizedProfileContext? _pendingContext;
  AppLifecycleState _lifecycle = AppLifecycleState.resumed;
  RegistryProfile? _selected;
  String? _error;
  bool _errorIsCreation = false;
  bool _busy = false;
  bool _creating = false;
  String? _progress;
  Timer? _idleTimer;
  int _requestGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _container = ProviderScope.containerOf(context, listen: false);
  }

  void _setFinancialSource(FinancialDatabaseSource? bound) {
    _container?.read(financialDatabaseSourceProvider.notifier).state =
        bound ?? AppDatabase.instance;
  }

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
      _setFinancialSource(null);
      setState(() => _context = null);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    debugPrint('[ProfileAuth] lifecycle_${state.name}');
    _lifecycle = state;
    if (state == AppLifecycleState.resumed) {
      final pending = _pendingContext;
      _pendingContext = null;
      if (pending != null && widget.session.isCurrent(pending)) {
        setState(() => _context = pending);
      }
      return;
    }
    // An Android focus change can occur while the PIN hash is running. There
    // is no financial surface to hide while the shell is already locked.
    if ((state == AppLifecycleState.inactive && _context != null) ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _hideAndLock(background: true);
    }
  }

  void _hideAndLock({bool background = false}) {
    _setFinancialSource(null);
    unawaited(_maskWidget());
    if (!_creating) _requestGeneration++;
    _destinationPin.clear();
    setState(() {
      _context = null;
      _pendingContext = null;
      _error = null;
    });
    if (background) {
      widget.session.onBackground();
    } else {
      widget.session.logout();
    }
  }

  Future<void> _create() async {
    if (_busy) return;
    final name = _name.text.trim();
    final pin = _newPin.text;
    if (name.isEmpty || !RegExp(r'^\d{4,16}$').hasMatch(pin)) {
      setState(() {
        _errorIsCreation = true;
        _error = 'Enter a profile name and a 4–16 digit new PIN.';
      });
      return;
    }
    final request = ++_requestGeneration;
    setState(() {
      _busy = true;
      _creating = true;
      _progress = 'Creating profile…';
      _error = null;
    });
    debugPrint('[ProfileAuth] enrollment_started');
    try {
      final profile = await widget.registry.createEmpty(name, 'INR');
      await widget.uuidPins.enroll(profile.uuid, pin);
      if (!mounted || request != _requestGeneration) return;
      _name.clear();
      _newPin.clear();
      await _loadProfiles();
      if (mounted) setState(() => _selected = profile);
      debugPrint('[ProfileAuth] enrollment_completed');
    } catch (_) {
      debugPrint('[ProfileAuth] enrollment_failed');
      if (mounted && request == _requestGeneration) {
        setState(() {
          _errorIsCreation = true;
          _error = 'Profile setup did not finish. Please try again.';
        });
      }
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          _creating = false;
          _progress = null;
        });
    }
  }

  Future<void> _unlock(RegistryProfile profile) async {
    if (_busy) return;
    final pin = _destinationPin.text;
    if (!RegExp(r'^\d{4,16}$').hasMatch(pin)) {
      debugPrint('[ProfileAuth] unlock_invalidInput');
      setState(() {
        _errorIsCreation = false;
        _error = 'Enter your 4–16 digit destination PIN.';
      });
      return;
    }
    final request = ++_requestGeneration;
    setState(() {
      _selected = profile;
      _context = null;
      _error = null;
      _busy = true;
      _progress = 'Checking PIN…';
    });
    debugPrint('[ProfileAuth] unlock_started');
    String? failureMessage;
    try {
      final context = await widget.session.unlockWithPin(profile.uuid, pin);
      if (!mounted ||
          request != _requestGeneration ||
          !widget.session.isCurrent(context)) return;
      _surfaceEpoch++;
      _setFinancialSource(
          ProfileBoundDatabaseSource(widget.manager, widget.session, context));
      if (_lifecycle == AppLifecycleState.resumed) {
        setState(() => _context = context);
      } else {
        _pendingContext = context;
      }
      debugPrint('[ProfileAuth] unlock_completed');
    } catch (error) {
      debugPrint(error is ProfileUnlockException
          ? '[ProfileAuth] unlock_${error.reason.name}'
          : '[ProfileAuth] unlock_service_error');
      failureMessage = _unlockMessage(error);
    } finally {
      if (mounted && request == _requestGeneration) {
        FocusScope.of(context).unfocus();
      }
      _destinationPin.clear();
      if (mounted)
        setState(() {
          _busy = false;
          _progress = null;
          if (request == _requestGeneration && failureMessage != null) {
            _errorIsCreation = false;
            _error = failureMessage;
          }
        });
    }
  }

  String _unlockMessage(Object error) {
    if (error is ProfileUnlockException) {
      switch (error.reason) {
        case ProfileUnlockFailure.invalidPin:
          return 'PIN not accepted. Check the selected profile and try again. '
              'Too many attempts temporarily lock PIN entry.';
        case ProfileUnlockFailure.interrupted:
          return 'Authentication was interrupted. Enter the PIN again.';
        case ProfileUnlockFailure.unavailable:
          return 'This profile is unavailable for internal testing.';
      }
    }
    return 'Unable to unlock this profile. Please try again.';
  }

  Future<void> _biometric() async {
    if (_busy) return;
    final selected = _selected;
    if (selected == null) return;
    final request = _requestGeneration;
    setState(() {
      _busy = true;
      _progress = 'Checking biometrics…';
      _error = null;
    });
    try {
      final context = await widget.session.reunlockWithBiometric(selected.uuid);
      if (!mounted ||
          request != _requestGeneration ||
          !widget.session.isCurrent(context)) return;
      _surfaceEpoch++;
      _setFinancialSource(
          ProfileBoundDatabaseSource(widget.manager, widget.session, context));
      if (_lifecycle == AppLifecycleState.resumed) {
        setState(() => _context = context);
      } else {
        _pendingContext = context;
      }
    } catch (_) {
      if (mounted && request == _requestGeneration) {
        setState(() {
          _errorIsCreation = false;
          _error =
              'Biometric unlock was not completed. Use the destination PIN.';
        });
      }
    } finally {
      if (mounted)
        setState(() {
          _busy = false;
          _progress = null;
        });
    }
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _requestGeneration++;
    _setFinancialSource(null);
    widget.session.logout();
    _name.dispose();
    _newPin.dispose();
    _destinationPin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authorized = _context;
    final selected = _selected;
    if (authorized != null && widget.session.isCurrent(authorized)) {
      final profile = selected!;
      final Widget surface = widget.financialBody == null
          ? InternalProfileFinancialApp(
              key: ValueKey('financial-surface-$_surfaceEpoch'),
              profile: profile,
              uuid: profile.uuid,
              onLock: _hideAndLock,
              onSwitch: _hideAndLock,
            )
          : MaterialApp(
              key: ValueKey('financial-surface-$_surfaceEpoch'),
              home: Scaffold(
                appBar: AppBar(
                    title: Text(profile.name),
                    actions: [
                      TextButton(
                          onPressed: _hideAndLock, child: const Text('Lock')),
                    ]),
                body: widget.financialBody,
              ),
            );
      return FinancialProfileScope(
        authorizedContext: authorized,
        manager: widget.manager,
        session: widget.session,
        extraOverrides: [
          internalProfileModeProvider.overrideWithValue(true),
          authProvider.overrideWith((ref) => InternalProfileAuthNotifier(
                registry: widget.registry,
                uuid: profile.uuid,
                profile: _syntheticUserProfile(profile),
                onLock: _hideAndLock,
              )),
        ],
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) {
            if (widget.session.isCurrent(authorized)) {
              widget.session.recordActivity(authorized);
            }
          },
          child: surface,
        ),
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
              selected: _selected?.uuid == profile.uuid,
              onTap: _busy
                  ? null
                  : () {
                      _hideAndLock();
                      setState(() => _selected = profile);
                    }),
        if (_selected != null)
          Text('Selected profile: ${_selected!.name}',
              key: const Key('selected-profile')),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Unlock selected profile'),
        ),
        TextField(
            key: const Key('destination-pin-input'),
            controller: _destinationPin,
            obscureText: true,
            keyboardType: TextInputType.number,
            enabled: !_busy,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(labelText: 'Destination PIN')),
        if (selected != null)
          TextButton(
              onPressed: _busy ? null : () => _unlock(selected),
              child: Text('Unlock ${selected.name}')),
        if (selected != null)
          TextButton(
              onPressed: _busy ? null : _biometric,
              child: const Text('Re-unlock with biometrics')),
        if (_error != null && !_errorIsCreation)
          Text(_error!, key: const Key('profile-error')),
        if (_busy && !_creating)
          Row(children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 12),
            Text(_progress ?? 'Please wait…'),
          ]),
        const Divider(),
        const Padding(
          padding: EdgeInsets.all(12),
          child: Text('Create a new empty test profile'),
        ),
        TextField(
            key: const Key('profile-name-input'),
            controller: _name,
            enabled: !_busy,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(labelText: 'New profile name')),
        TextField(
            key: const Key('new-profile-pin-input'),
            controller: _newPin,
            obscureText: true,
            keyboardType: TextInputType.number,
            enabled: !_busy,
            onChanged: (_) => setState(() => _error = null),
            decoration: const InputDecoration(labelText: 'New profile PIN')),
        if (_error != null && _errorIsCreation)
          Text(_error!, key: const Key('profile-error')),
        if (_busy && _creating)
          Row(children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 12),
            Text(_progress ?? 'Please wait…'),
          ]),
        TextButton(
            onPressed: _busy ? null : _create,
            child: const Text('Create empty profile')),
      ]),
    ));
  }
}

UserProfile _syntheticUserProfile(RegistryProfile profile) => UserProfile(
      id: int.parse(profile.uuid.substring(0, 8), radix: 16),
      name: profile.name,
      preferredCurrency: profile.currency,
      pinHash: '',
      biometricEnabled: false,
      themePreference: 'dark',
      reminderEnabled: false,
      reminderTime: '20:00',
    );
