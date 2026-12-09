import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/profiles/profile_foundation.dart';
import 'package:money_manager/core/profiles/profile_internal_test_shell.dart';
import 'package:money_manager/core/profiles/profile_pin_authenticator.dart';

void main() {
  testWidgets('enrollment captures the PIN for the profile being created',
      (tester) async {
    final registry = _DelayedRegistry('/unused-test-root');
    final pins = _TestPins(registry);
    final session = ProfileSession(registry, pins, _Biometrics());
    final manager =
        ProfileDatabaseManager('/unused-test-root', registry, session);

    await tester.pumpWidget(ProviderScope(
      child: ProfileInternalTestShell(
        registry: registry,
        session: session,
        manager: manager,
        uuidPins: pins,
        financialBody: const Text('Authorized finance'),
      ),
    ));
    await tester.pump();
    await tester.enterText(
        find.byKey(const Key('profile-name-input')), 'Surya');
    await tester.enterText(
        find.byKey(const Key('new-profile-pin-input')), '1234');
    await tester.tap(find.text('Create empty profile'));
    await tester.pump();
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('new-profile-pin-input')))
            .enabled,
        isFalse);
    expect(
        tester
            .widget<TextButton>(
                find.widgetWithText(TextButton, 'Create empty profile'))
            .onPressed,
        isNull);
    registry.release.complete();
    await tester.pump();
    final profile = (await registry.list()).single;
    expect(await pins.verifyDestinationPin(profile, '1234'), isTrue);
    expect(await pins.verifyDestinationPin(profile, '5678'), isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('two profiles unlock only with their own PIN and clear errors',
      (tester) async {
    final registry = _DelayedRegistry('/unused-test-root')..release.complete();
    final pins = _TestPins(registry);
    final session = ProfileSession(registry, pins, _Biometrics());
    final manager =
        ProfileDatabaseManager('/unused-test-root', registry, session);
    await tester.pumpWidget(ProviderScope(
      child: ProfileInternalTestShell(
        registry: registry,
        session: session,
        manager: manager,
        uuidPins: pins,
        financialBody: const Text('Authorized finance'),
      ),
    ));
    await tester.pump();

    Future<void> create(String name, String pin) async {
      await tester.enterText(find.byKey(const Key('profile-name-input')), name);
      await tester.enterText(
          find.byKey(const Key('new-profile-pin-input')), pin);
      await tester.ensureVisible(find.text('Create empty profile'));
      await tester.tap(find.text('Create empty profile'));
      await tester.pump();
    }

    await create('Surya', '1234');
    expect(find.text('Selected profile: Surya'), findsOneWidget);
    await tester.tap(find.text('Unlock Surya'));
    await tester.pump();
    expect(find.text('Enter your 4–16 digit destination PIN.'), findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('destination-pin-input')), '1234');
    await tester.pump();
    expect(find.byKey(const Key('profile-error')), findsNothing);
    await tester.ensureVisible(find.text('Unlock Surya'));
    await tester.tap(find.text('Unlock Surya'));
    await tester.pump();
    expect(find.text('Authorized finance'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Authorized finance'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.tap(find.text('Re-unlock with biometrics'));
    await tester.pump();
    expect(find.text('Authorized finance'), findsOneWidget);
    await tester.tap(find.text('Lock'));
    await tester.pump();

    await create('Rama', '5678');
    expect(find.text('Selected profile: Rama'), findsOneWidget);
    await tester.ensureVisible(find.text('Re-unlock with biometrics'));
    await tester.tap(find.text('Re-unlock with biometrics'));
    await tester.pump();
    expect(find.text('Authorized finance'), findsNothing);
    expect(find.textContaining('Biometric unlock was not completed'),
        findsOneWidget);
    await tester.enterText(
        find.byKey(const Key('destination-pin-input')), '1234');
    await tester.ensureVisible(find.text('Unlock Rama'));
    await tester.tap(find.text('Unlock Rama'));
    await tester.pump();
    expect(find.text('Authorized finance'), findsNothing);
    expect(find.textContaining('PIN not accepted'), findsOneWidget);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('destination-pin-input')))
            .enabled,
        isTrue);
    await tester.enterText(
        find.byKey(const Key('destination-pin-input')), '5678');
    await tester.pump();
    expect(find.byKey(const Key('profile-error')), findsNothing);
    await tester.ensureVisible(find.text('Unlock Rama'));
    await tester.tap(find.text('Unlock Rama'));
    await tester.pump();
    expect(find.text('Authorized finance'), findsOneWidget);
    await tester.tap(find.text('Lock'));
    await tester.pump();

    await tester.tap(find.text('Surya'));
    await tester.pump();
    await tester.enterText(
        find.byKey(const Key('destination-pin-input')), '1234');
    await tester.ensureVisible(find.text('Unlock Surya'));
    await tester.tap(find.text('Unlock Surya'));
    await tester.pump();
    expect(find.text('Authorized finance'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('focus loss during PIN check reveals finance only after resume',
      (tester) async {
    final registry = _DelayedRegistry('/unused-test-root')..release.complete();
    final pins = _TestPins(registry);
    final session = ProfileSession(registry, pins, _Biometrics());
    final manager =
        ProfileDatabaseManager('/unused-test-root', registry, session);
    await tester.pumpWidget(ProviderScope(
      child: ProfileInternalTestShell(
        registry: registry,
        session: session,
        manager: manager,
        uuidPins: pins,
        financialBody: const Text('Authorized finance'),
      ),
    ));
    await tester.pump();
    await tester.enterText(
        find.byKey(const Key('profile-name-input')), 'Surya');
    await tester.enterText(
        find.byKey(const Key('new-profile-pin-input')), '1234');
    await tester.tap(find.text('Create empty profile'));
    await tester.pump();

    final pending = Completer<bool>();
    pins.nextVerification = pending.future;
    await tester.enterText(
        find.byKey(const Key('destination-pin-input')), '1234');
    await tester.tap(find.text('Unlock Surya'));
    await tester.pump();
    expect(find.text('Checking PIN…'), findsOneWidget);
    expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Unlock Surya'))
            .onPressed,
        isNull);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    pending.complete(true);
    await tester.pump();
    expect(find.text('Authorized finance'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Authorized finance'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

class _DelayedRegistry extends ProfileRegistry {
  _DelayedRegistry(super.root);
  final release = Completer<void>();
  final profiles = <RegistryProfile>[];

  @override
  Future<RegistryProfile> createEmpty(String name, String currency) async {
    await release.future;
    final profile = RegistryProfile(
        newProfileUuid(), null, name, currency, ProfileLedgerState.empty);
    profiles.add(profile);
    return profile;
  }

  @override
  Future<List<RegistryProfile>> list() async => List.of(profiles);

  @override
  Future<RegistryProfile?> find(String uuid) async {
    for (final profile in profiles) {
      if (profile.uuid == uuid) return profile;
    }
    return null;
  }

  @override
  Future<void> markCredentialReady(String uuid) async {}
}

class _TestPins extends UuidProfilePinAuthenticator {
  _TestPins(ProfileRegistry registry) : super(registry, _UnusedSecrets());
  final stored = <String, String>{};
  Future<bool>? nextVerification;

  @override
  Future<void> enroll(String uuid, String pin) async {
    stored[uuid] = pin;
  }

  @override
  Future<bool> verifyDestinationPin(RegistryProfile profile, String pin) async {
    final pending = nextVerification;
    nextVerification = null;
    return await (pending ?? Future.value(stored[profile.uuid] == pin));
  }
}

class _UnusedSecrets implements ProfileSecretStore {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
}

class _Biometrics implements ProfileBiometricAuthenticator {
  @override
  Future<bool> authenticateSameProfile(String uuid) async => true;
}
