import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/database/daos/category_dao.dart';
import 'package:money_manager/models/category.dart';
import 'package:money_manager/pages/categories/category_removal_dialog.dart';
import 'package:money_manager/providers/auth_provider.dart';
import 'package:money_manager/providers/categories_provider.dart';

const shopping = Category(
    id: 2,
    name: 'Shopping',
    icon: 'category',
    color: '757575',
    type: 'expense',
    isDefault: false);
const food = Category(
    id: 1,
    name: 'Food',
    icon: 'category',
    color: '757575',
    type: 'expense',
    isDefault: false);

class _Auth extends AuthNotifier {
  @override
  Future<void> checkProfile() async {}
}

class _Categories extends CategoriesNotifier {
  _Categories(super.ref) {
    state = CategoriesState(categories: [food, shopping]);
  }

  int writes = 0;

  @override
  Future<void> loadCategories() async {}

  @override
  Future<CategoryDeletionImpact> deletionImpact(int id) async => (
        transactions: 25,
        totalMinor: 1845000,
        splits: 1,
        budgets: 2,
        templates: 3,
        children: 0,
      );

  @override
  Future<bool> deleteCategory(int id,
      {required CategoryRemoval action,
      required CategoryDeletionImpact confirmedImpact,
      int? destinationId}) async {
    writes++;
    return true;
  }
}

void main() {
  testWidgets(
      'category removal defaults to archive, requires a destination and cancels without writes',
      (tester) async {
    late _Categories notifier;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith((_) => _Auth()),
        categoriesProvider.overrideWith((ref) => notifier = _Categories(ref)),
      ],
      child: MaterialApp(
          home: Scaffold(
        body: Consumer(
            builder: (context, ref, _) => TextButton(
                  onPressed: () =>
                      confirmCategoryRemoval(context, ref, shopping),
                  child: const Text('Remove Shopping'),
                )),
      )),
    ));
    await tester.tap(find.text('Remove Shopping'));
    await tester.pumpAndSettle();
    expect(find.text('25 transactions totaling ₹18,450.00'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Archive'), findsOneWidget);
    expect(find.text('2 budgets (used by Money Map)'), findsOneWidget);
    expect(find.text('3 transaction templates'), findsOneWidget);
    await tester.tap(find.text('Move to another category'));
    await tester.pumpAndSettle();
    final button = tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Delete'));
    expect(button.onPressed, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(notifier.writes, 0);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
