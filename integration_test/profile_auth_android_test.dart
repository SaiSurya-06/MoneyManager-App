import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:money_manager/core/profiles/internal_profile_app.dart';
import 'package:money_manager/core/profiles/profile_bound_database.dart';
import 'package:money_manager/core/profiles/profile_foundation.dart';
import 'package:money_manager/core/profiles/profile_pin_authenticator.dart';
import 'package:money_manager/core/profiles/profile_scope.dart';
import 'package:money_manager/providers/accounts_provider.dart';
import 'package:money_manager/main.dart' show internalIndependentProfiles;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('independent profile authentication persists across restart',
      (tester) async {
    expect(internalIndependentProfiles, isTrue);
    var now = DateTime.utc(2026, 12, 9);
    Future<void> start() async {
      await tester.pumpWidget(ProviderScope(
          child: InternalProfileApp(clock: () => now)));
      await _waitFor(tester, find.text('Independent profiles — internal test'));
    }

    Future<void> tapButton(String label) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 400));
      final button = find.widgetWithText(TextButton, label);
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
    }

    Future<void> create(String name, String pin) async {
      await tester.enterText(find.byKey(const Key('profile-name-input')), name);
      await tester.enterText(
          find.byKey(const Key('new-profile-pin-input')), pin);
      await tapButton('Create empty profile');
      await _waitFor(tester, find.text('Selected profile: $name'));
    }

    Future<void> unlock(String name, String pin) async {
      final pinField = find.byKey(const Key('destination-pin-input'));
      await tester.enterText(pinField, pin);
      await tester.pump();
      expect(
          tester
              .widget<TextField>(pinField)
              .controller!
              .text.length,
          pin.length);
      await tester.ensureVisible(find.text('Unlock $name'));
      expect(
          tester
              .widget<TextField>(pinField)
              .controller!
              .text.length,
          pin.length);
      await tapButton('Unlock $name');
      await _waitFor(tester, find.byKey(const Key('active-profile-name')));
    }

    await start();
    await create('Synthetic Personal', '1379');
    await tapButton('Unlock Synthetic Personal');
    await _waitFor(tester, find.text('Enter your 4–16 digit destination PIN.'));
    await unlock('Synthetic Personal', '1379');
    now = now.add(const Duration(minutes: 6));
    await _waitFor(tester, find.text('Selected profile: Synthetic Personal'));
    expect(find.byKey(const Key('active-profile-name')), findsNothing);
    await unlock('Synthetic Personal', '1379');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await _waitFor(tester, find.text('Selected profile: Synthetic Personal'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.byKey(const Key('active-profile-name')), findsNothing);
    await unlock('Synthetic Personal', '1379');
    await tester.tap(find.text('Lock'));
    await _waitFor(tester, find.text('Selected profile: Synthetic Personal'));

    await create('Synthetic Business', '8642');
    await tester.enterText(
        find.byKey(const Key('destination-pin-input')), '1379');
    await tapButton('Unlock Synthetic Business');
    await _waitFor(tester, find.textContaining('PIN not accepted'));
    expect(find.byKey(const Key('active-profile-name')), findsNothing);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('destination-pin-input')))
            .enabled,
        isTrue);
    await tester.pumpWidget(const SizedBox());
    await start();
    await _waitFor(tester, find.text('Synthetic Business'));
    await tester.ensureVisible(find.text('Synthetic Business'));
    await tester.tap(find.text('Synthetic Business'));
    await unlock('Synthetic Business', '8642');
    await tester.tap(find.text('Lock'));
    await _waitFor(tester, find.text('Selected profile: Synthetic Business'));

    await tester.pumpWidget(const SizedBox());
    await start();
    await _waitFor(tester, find.text('Synthetic Personal'));
    await tester.ensureVisible(find.text('Synthetic Personal'));
    await tester.tap(find.text('Synthetic Personal'));
    await unlock('Synthetic Personal', '1379');
    await tester.tap(find.text('Lock'));
    await _waitFor(tester, find.text('Selected profile: Synthetic Personal'));
    await tester.ensureVisible(find.text('Synthetic Business'));
    await tester.tap(find.text('Synthetic Business'));
    await unlock('Synthetic Business', '8642');
  });

  testWidgets('internal financial screens show only the unlocked profile',
      (tester) async {
    final support = await getApplicationSupportDirectory();
    final root = p.join(support.path,
        'internal-financial-test-${DateTime.now().microsecondsSinceEpoch}');
    final registry = ProfileRegistry(root);
    final pins = UuidProfilePinAuthenticator(
        registry, SecureProfileSecretStore(const FlutterSecureStorage()));
    final session = ProfileSession(registry, pins,
        DeviceProfileBiometricAuthenticator(LocalAuthentication()));
    final manager = ProfileDatabaseManager(root, registry, session);
    final alpha = await registry.createEmpty('Ledger Alpha', 'INR');
    final beta = await registry.createEmpty('Ledger Beta', 'INR');
    await pins.enroll(alpha.uuid, '1379');
    await pins.enroll(beta.uuid, '8642');
    Future<void> seed(RegistryProfile profile, String pin, String accountName,
        String title) async {
      final context = await session.unlockWithPin(profile.uuid, pin);
      await manager.withDatabase(context, (db) async {
        final accountId = await db.insert('account', {
          'name': accountName,
          'type': 'cash',
          'icon': 'wallet',
          'color': '000000',
          'created_at': DateTime.utc(2026, 12, 9).toIso8601String(),
        });
        await db.insert('transaction_log', {
          'account_id': accountId,
          'category_id': 1,
          'title': title,
          'amount': 10.0,
          'amount_minor': 1000,
          'type': 'income',
          'date': DateTime.utc(2026, 12, 9).toIso8601String(),
          'created_at': DateTime.utc(2026, 12, 9).toIso8601String(),
        });
      });
    }

    await seed(alpha, '1379', 'Alpha Checking', 'Alpha salary');
    await seed(beta, '8642', 'Beta Checking', 'Beta invoice');
    await manager.close();
    await registry.close();
    final persisted = await openDatabase(
        p.join(root, 'profiles', alpha.uuid, 'finance.db'),
        readOnly: true);
    debugPrint(
        '[ProfileSeed] root=$root accounts=${(await persisted.query('account')).length}');
    await persisted.close();

    Future<void> start() async {
      await tester.pumpWidget(
          ProviderScope(child: InternalProfileApp(root: root)));
      await _waitFor(tester, find.text('Ledger Alpha'));
    }

    Future<void> unlock(String name, String pin) async {
      final tile = find.text(name);
      await tester.ensureVisible(tile);
      await tester.pump();
      await tester.tap(tile);
      await tester.pump();
      await tester.enterText(
          find.byKey(const Key('destination-pin-input')), pin);
      final button = find.text('Unlock $name');
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await _waitFor(tester, find.byKey(const Key('active-profile-name')));
    }

    Future<void> openAccounts() async {
      final tab = find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text('Accounts'));
      await tester.tap(tab);
      await tester.pump(const Duration(milliseconds: 500));
    }

    await start();
    await unlock('Ledger Alpha', '1379');
    expect(find.text('Profile: Ledger Alpha'), findsOneWidget);
    final container = ProviderScope.containerOf(
        tester.element(find.byKey(const Key('internal-profile-banner'))),
        listen: false);
    final source = container.read(financialDatabaseSourceProvider);
    final accounts = container.read(accountsProvider);
    debugPrint('[ProfileDiag] source=${source.runtimeType} '
        'accounts=${accounts.accounts.length} error=${accounts.errorMessage} '
        'path=${source is ProfileBoundDatabaseSource ? source.profilePath : 'legacy'}');
    expect(source, isA<ProfileBoundDatabaseSource>());
    await openAccounts();
    final onDisk = await openDatabase(
        p.join(root, 'profiles', alpha.uuid, 'finance.db'),
        readOnly: true);
    debugPrint(
        '[ProfileSeed] during app alpha accounts=${(await onDisk.query('account')).length}');
    await onDisk.close();
    await _waitFor(tester, find.text('Alpha Checking'));
    expect(find.text('Beta Checking'), findsNothing);

    await tester.tap(find.byKey(const Key('switch-profile-button')));
    await _waitFor(tester, find.text('Selected profile: Ledger Alpha'));
    await unlock('Ledger Beta', '8642');
    expect(find.text('Profile: Ledger Beta'), findsOneWidget);
    await openAccounts();
    await _waitFor(tester, find.text('Beta Checking'));
    expect(find.text('Alpha Checking'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await start();
    await unlock('Ledger Alpha', '1379');
    await openAccounts();
    final reopened = await openDatabase(
        p.join(root, 'profiles', alpha.uuid, 'finance.db'),
        readOnly: true);
    debugPrint(
        '[ProfileSeed] after restart alpha accounts=${(await reopened.query('account')).length}');
    await reopened.close();
    await _waitFor(tester, find.text('Alpha Checking'));
    expect(find.text('Beta Checking'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Android SQLite and secure storage keep UUID ledgers isolated',
      (tester) async {
    final support = await getApplicationSupportDirectory();
    final root = p.join(support.path,
        'android-isolation-${DateTime.now().microsecondsSinceEpoch}');
    final registry = ProfileRegistry(root);
    final pins = UuidProfilePinAuthenticator(
        registry, SecureProfileSecretStore(const FlutterSecureStorage()));
    final session = ProfileSession(registry, pins,
        DeviceProfileBiometricAuthenticator(LocalAuthentication()));
    final manager = ProfileDatabaseManager(root, registry, session);
    try {
      final personal = await registry.createEmpty('Synthetic Ledger A', 'INR');
      final business = await registry.createEmpty('Synthetic Ledger B', 'INR');
      await pins.enroll(personal.uuid, '1379');
      await pins.enroll(business.uuid, '8642');
      final a = await session.unlockWithPin(personal.uuid, '1379');
      await manager.withDatabase(a, (db) async {
        await db.insert('account', {
          'name': 'Synthetic private account',
          'type': 'cash',
          'icon': 'wallet',
          'color': '000000',
          'created_at': DateTime.utc(2026, 12, 9).toIso8601String(),
        });
      });
      await expectLater(session.unlockWithPin(business.uuid, '1379'),
          throwsA(isA<ProfileUnlockException>()));
      final b = await session.unlockWithPin(business.uuid, '8642');
      await manager.withDatabase(b, (db) async {
        expect(await db.query('account'), isEmpty);
      });
      await expectLater(manager.withDatabase(a, (db) => db.query('account')),
          throwsStateError);
      final aAgain = await session.unlockWithPin(personal.uuid, '1379');
      await manager.withDatabase(aAgain, (db) async {
        expect((await db.query('account')).single['name'],
            'Synthetic private account');
      });
    } finally {
      await manager.close();
      await registry.close();
    }
  });
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    await tester.pump(const Duration(milliseconds: 500));
    if (finder.evaluate().isNotEmpty) return;
  }
  final visible = tester
      .widgetList<Text>(find.byType(Text))
      .map((text) => text.data)
      .whereType<String>()
      .take(40)
      .toList();
  fail('Timed out waiting for expected profile UI. Visible text: $visible');
}
