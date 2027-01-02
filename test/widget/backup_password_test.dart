import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/widgets/common/backup_password.dart';

/// The password that encrypts the Google Drive backup.
void main() {
  final sent = <String>[];
  String? answer;

  Future<void> open(WidgetTester tester, {required bool choosing}) async {
    sent.clear();
    answer = null;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BackupPasswordDialog(
          title: 'Title',
          message: 'Message',
          action: 'Go',
          choosing: choosing,
          onSubmit: (password) async {
            sent.add(password);
            return answer;
          },
        ),
      ),
    ));
  }

  Future<void> submit(WidgetTester tester, String password, [String? repeat]) async {
    await tester.enterText(find.byType(TextField).first, password);
    if (repeat != null) await tester.enterText(find.byType(TextField).last, repeat);
    await tester.tap(find.text('Go'));
    await tester.pump();
  }

  testWidgets('a new password must be hard to guess and typed twice', (tester) async {
    await open(tester, choosing: true);
    await submit(tester, 'short', 'short');
    expect(find.text('Use at least 10 characters.'), findsOneWidget);
    await submit(tester, 'password1234', 'password1234');
    expect(find.textContaining('too easy to guess'), findsOneWidget);
    await submit(tester, 'long enough', 'long enouhg');
    expect(find.text('The two passwords are not the same.'), findsOneWidget);
    expect(sent, isEmpty);
    await submit(tester, 'long enough', 'long enough');
    expect(sent, ['long enough']);
  });

  testWidgets('a wrong password is told and can be corrected', (tester) async {
    await open(tester, choosing: false);
    answer = 'This password does not open the backup.';
    await submit(tester, 'guess');
    await tester.pump();
    expect(find.text(answer!), findsOneWidget);
    answer = null;
    await submit(tester, 'right');
    expect(sent, ['guess', 'right']);
  });
}
