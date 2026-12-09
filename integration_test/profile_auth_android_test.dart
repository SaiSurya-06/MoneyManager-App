import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:money_manager/core/profiles/internal_profile_app.dart';
import 'package:money_manager/main.dart' show internalIndependentProfiles;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('independent profile authentication persists across restart',
      (tester) async {
    expect(internalIndependentProfiles, isTrue);
    Future<void> start() async {
      await tester.pumpWidget(const ProviderScope(child: InternalProfileApp()));
      await _waitFor(tester, find.text('Independent profiles — internal test'));
    }

    Future<void> create(String name, String pin) async {
      await tester.enterText(find.byKey(const Key('profile-name-input')), name);
      await tester.enterText(
          find.byKey(const Key('new-profile-pin-input')), pin);
      await tester.ensureVisible(find.text('Create empty profile'));
      await tester.tap(find.text('Create empty profile'));
      await _waitFor(tester, find.text('Selected profile: $name'));
    }

    Future<void> unlock(String name, String pin) async {
      await tester.enterText(
          find.byKey(const Key('destination-pin-input')), pin);
      await tester.ensureVisible(find.text('Unlock $name'));
      await tester.tap(find.text('Unlock $name'));
      await _waitFor(tester, find.text('Internal isolated financial summary'));
    }

    await start();
    await create('Synthetic Personal', '1379');
    await tester.tap(find.text('Unlock Synthetic Personal'));
    await _waitFor(tester, find.text('Enter your 4–16 digit destination PIN.'));
    await unlock('Synthetic Personal', '1379');
    await tester.tap(find.text('Lock'));
    await _waitFor(tester, find.text('Selected profile: Synthetic Personal'));

    await create('Synthetic Business', '8642');
    await tester.enterText(
        find.byKey(const Key('destination-pin-input')), '1379');
    await tester.ensureVisible(find.text('Unlock Synthetic Business'));
    await tester.tap(find.text('Unlock Synthetic Business'));
    await _waitFor(tester, find.textContaining('PIN not accepted'));
    expect(find.text('Internal isolated financial summary'), findsNothing);
    expect(
        tester
            .widget<TextField>(find.byKey(const Key('destination-pin-input')))
            .enabled,
        isTrue);
    await unlock('Synthetic Business', '8642');
    await tester.tap(find.text('Lock'));
    await _waitFor(tester, find.text('Selected profile: Synthetic Business'));

    await tester.pumpWidget(const SizedBox());
    await start();
    await tester.ensureVisible(find.text('Synthetic Personal'));
    await tester.tap(find.text('Synthetic Personal'));
    await unlock('Synthetic Personal', '1379');
    await tester.tap(find.text('Lock'));
    await tester.ensureVisible(find.text('Synthetic Business'));
    await tester.tap(find.text('Synthetic Business'));
    await unlock('Synthetic Business', '8642');
  });
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 120; attempt++) {
    await tester.pump(const Duration(milliseconds: 500));
    if (finder.evaluate().isNotEmpty) return;
  }
  fail('Timed out waiting for expected profile UI');
}
