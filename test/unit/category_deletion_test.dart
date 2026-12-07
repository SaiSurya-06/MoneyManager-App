import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:money_manager/core/database/daos/category_dao.dart';
import 'package:money_manager/core/database/database.dart';
import 'package:money_manager/core/database/daos/account_dao.dart';
import 'package:money_manager/core/database/daos/transaction_dao.dart';
import 'package:money_manager/core/backup/backup_service.dart';
import 'package:money_manager/models/account.dart';
import 'package:money_manager/models/category.dart';
import 'package:money_manager/models/transaction.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' hide Transaction;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  test(
      'Deleting Shopping without a decision preserves all 25 transactions and Food',
      () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false));
    AppDatabase.setMockDatabase(db);
    addTearDown(db.close);
    await db.execute(
        'CREATE TABLE category (id INTEGER PRIMARY KEY, name TEXT, icon TEXT DEFAULT "category", color TEXT DEFAULT "757575", parent_id INTEGER, type TEXT, is_archived INTEGER DEFAULT 0, is_uncategorized INTEGER DEFAULT 0, is_default INTEGER DEFAULT 0)');
    await db.execute(
        'CREATE TABLE transaction_log (id INTEGER PRIMARY KEY, category_id INTEGER, subcategory_id INTEGER, type TEXT, amount_minor INTEGER, parent_id INTEGER)');
    await db.execute(
        'CREATE TABLE budget (id INTEGER PRIMARY KEY, category_id INTEGER, month TEXT)');
    await db.execute(
        'CREATE TABLE transaction_template (id INTEGER PRIMARY KEY, category_id INTEGER, type TEXT)');
    await db.insert('category', {'id': 1, 'name': 'Food', 'type': 'expense'});
    await db
        .insert('category', {'id': 2, 'name': 'Shopping', 'type': 'expense'});
    for (var id = 1; id <= 25; id++) {
      await db.insert('transaction_log', {
        'id': id,
        'category_id': 2,
        'type': 'expense',
        'amount_minor': 73800,
      });
    }

    Object? deletionError;
    try {
      await CategoryDao().deleteCategory(2);
    } catch (error) {
      deletionError = error;
    }
    expect(
        await db.query('transaction_log', where: 'category_id = 1'), isEmpty);
    expect(await db.query('transaction_log', where: 'category_id = 2'),
        hasLength(25));
    expect(deletionError, isA<StateError>());
  });

  group('Category operations on the application schema', () {
    final database = AppDatabase.instance;
    final categories = CategoryDao();
    final accounts = AccountDao();
    final transactions = TransactionDao();
    final date = DateTime(2026, 4, 1);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    late Directory directory;
    late Database db;
    late int shopping;

    Future<int> category(String name, {String type = 'expense'}) =>
        categories.insertCategory(Category(
            name: name,
            type: type,
            icon: 'category',
            color: '757575',
            isDefault: false));

    Future<int> account(String type, double opening) =>
        accounts.insertAccount(Account(
            name: type,
            type: type,
            balance: opening,
            icon: 'wallet',
            color: '757575',
            isShared: false,
            createdAt: date,
            limitAmount: type == 'Credit Card' ? 50000 : null));

    Future<int> transaction(int accountId,
            {String type = 'expense', int? categoryId, int? parentId}) =>
        transactions.insertTransaction(Transaction(
            accountId: accountId,
            categoryId: categoryId ?? shopping,
            title: 'Seed entry',
            type: type,
            amount: 123.45,
            date: date,
            parentId: parentId,
            note: 'Original note',
            isPrivate: true,
            createdAt: date));

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('category_deletion_');
      messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
      db = await database.database;
      await db.execute('PRAGMA foreign_keys = ON');
      shopping = await category('Test Shopping');
    });
    tearDown(() async {
      await database.close();
      messenger.setMockMethodCallHandler(paths, null);
      await directory.delete(recursive: true);
    });

    test('empty category can be deleted after impact review', () async {
      final impact = await categories.deletionImpact(shopping);
      expect(impact.hasDependencies, isFalse);
      expect(await categories.deleteCategory(shopping, confirmedImpact: impact),
          1);
      expect(await categories.getCategory(shopping), isNull);
    });

    test(
        'archive and restore preserve category labels and transaction references',
        () async {
      final id = await transaction(await account('Bank', 1000));
      final impact = await categories.deletionImpact(shopping);
      expect(impact.transactions, 1);
      expect(impact.totalMinor, 12345);
      final before = await db.query('transaction_log');
      await categories.deleteCategory(shopping,
          action: CategoryRemoval.archive, confirmedImpact: impact);
      final archived = (await categories.getCategory(shopping))!;
      expect(archived.isArchived, isTrue);
      expect(archived.name, 'Test Shopping');
      expect((await transactions.getTransaction(id))!.categoryId, archived.id);
      expect(await db.query('transaction_log'), before);
      expect(await categories.restoreCategory(shopping), 1);
      expect((await categories.getCategory(shopping))!.isArchived, isFalse);
    });

    test(
        'Uncategorized is type-specific, reusable, protected, and editable on the transaction',
        () async {
      final both = await category('Mixed', type: 'both');
      final bank = await account('Bank', 1500);
      final expense = await transaction(bank, categoryId: both);
      final income = await transaction(bank, type: 'income', categoryId: both);
      final nextExpense = await transaction(bank);
      await categories.deleteCategory(both,
          action: CategoryRemoval.uncategorized);
      await categories.deleteCategory(shopping,
          action: CategoryRemoval.uncategorized);
      final expenseRecord = (await transactions.getTransaction(expense))!;
      final incomeRecord = (await transactions.getTransaction(income))!;
      final incomeCategory =
          (await categories.getCategory(incomeRecord.categoryId))!;
      final expenseCategory =
          (await categories.getCategory(expenseRecord.categoryId))!;
      expect(incomeCategory.type, 'income');
      expect(expenseCategory.type, 'expense');
      expect(incomeCategory.isUncategorized && expenseCategory.isUncategorized,
          isTrue);
      expect((await transactions.getTransaction(nextExpense))!.categoryId,
          expenseCategory.id);
      await expectLater(
          categories.deleteCategory(expenseCategory.id!), throwsStateError);
      final newCategory = await category('Clothing');
      await transactions.updateTransaction(
          expenseRecord.copyWith(categoryId: newCategory), expenseRecord);
      expect((await transactions.getTransaction(expense))!.categoryId,
          newCategory);
    });

    test(
        'incompatible or stale choices and overlapping budgets leave records unchanged',
        () async {
      final income = await category('Income', type: 'income');
      final replacement = await category('Replacement');
      final bank = await account('Bank', 1000);
      final stale = await categories.deletionImpact(shopping);
      await transaction(bank);
      await expectLater(
          categories.deleteCategory(shopping,
              action: CategoryRemoval.archive, confirmedImpact: stale),
          throwsStateError);
      await expectLater(
          categories.deleteCategory(shopping,
              action: CategoryRemoval.reassign, destinationId: income),
          throwsStateError);
      for (final id in [shopping, replacement]) {
        await db.insert('budget', {
          'category_id': id,
          'month': '2026-04',
          'limit_amount': 100,
          'limit_amount_minor': 10000
        });
      }
      final before = await db.query('budget');
      await expectLater(
          categories.deleteCategory(shopping,
              action: CategoryRemoval.reassign, destinationId: replacement),
          throwsStateError);
      expect(await db.query('budget'), before);
      expect((await categories.getCategory(shopping))!.isArchived, isFalse);
    });

    test(
        'explicit move preserves split linkage, counts, balances, net worth and card liabilities',
        () async {
      final target = await category('Clothing');
      final bank = await account('Bank', 4000);
      final card = await account('Credit Card', 0);
      final parent = await transaction(bank);
      await transaction(bank, parentId: parent);
      await transaction(card);
      final impact = await categories.deletionImpact(shopping);
      expect(impact.transactions, 3);
      expect(impact.splits, 1);
      expect(impact.totalMinor, 24690);

      Future<({Map<int?, int> balances, int netWorth, int liability})>
          financials() async {
        final balances = await accounts.getAllAccounts();
        return (
          balances: {
            for (final account in balances)
              account.id: account.balanceMinorUnits
          },
          netWorth: balances.fold(
              0, (sum, account) => sum + account.balanceMinorUnits),
          liability: balances.fold(
              0, (sum, account) => sum + account.pendingPaymentMinorUnits),
        );
      }

      List<Map<String, Object?>> withoutCategories(
              List<Map<String, Object?>> rows) =>
          rows
              .map((row) => Map<String, Object?>.of(row)
                ..remove('category_id')
                ..remove('subcategory_id'))
              .toList();

      final opening = await financials();
      expect(opening.liability, 12345);
      final before = await db.query('transaction_log', orderBy: 'id');
      await categories.deleteCategory(shopping,
          action: CategoryRemoval.reassign,
          destinationId: target,
          confirmedImpact: impact);
      final after = await db.query('transaction_log', orderBy: 'id');
      expect(after, hasLength(before.length));
      expect(withoutCategories(after), withoutCategories(before));
      expect(after.where((row) => row['category_id'] == target), hasLength(3));
      final closing = await financials();
      expect(closing.balances, opening.balances);
      expect(closing.netWorth, opening.netWorth);
      expect(closing.liability, opening.liability);
    });

    test('v17 upgrade keeps the real ledger and retries after rollback',
        () async {
      await transaction(await account('Credit Card', 0));
      final categoriesBefore =
          await db.query('category', columns: ['id', 'name', 'type']);
      final transactionsBefore = await db.query('transaction_log', columns: [
        'id',
        'category_id',
        'account_id',
        'date',
        'amount_minor',
        'note'
      ]);
      final accountsBefore = await db.query('account',
          columns: ['id', 'balance_minor', 'initial_balance_minor']);
      await db.execute('DROP INDEX category_uncategorized_type');
      await db.execute('ALTER TABLE category DROP COLUMN is_archived');
      await db.execute('ALTER TABLE category DROP COLUMN is_uncategorized');
      await db
          .execute('ALTER TABLE account DROP COLUMN recurrence_resume_after');
      await db.execute(
          'ALTER TABLE transaction_log DROP COLUMN recurrence_resume_after');
      await db.execute('DROP TABLE monthly_report_catalog');
      await db.setVersion(17);
      final path = db.path;
      await database.close();

      Future<Database> open({bool fail = false}) =>
          databaseFactory.openDatabase(
            path,
            options: OpenDatabaseOptions(
              version: AppDatabase.schemaVersion,
              singleInstance: false,
              onUpgrade: (db, from, to) async {
                await database.upgradeDatabase(db, from, to);
                if (fail) throw StateError('Simulated upgrade interruption');
              },
            ),
          );
      await expectLater(open(fail: true), throwsStateError);
      final rolledBack = await databaseFactory.openDatabase(path,
          options: OpenDatabaseOptions(singleInstance: false));
      try {
        expect(await rolledBack.getVersion(), 17);
        final columns =
            await rolledBack.rawQuery('PRAGMA table_info(category)');
        expect(columns.map((column) => column['name']),
            isNot(contains('is_archived')));
        expect(
            await rolledBack.query('transaction_log', columns: [
              'id',
              'category_id',
              'account_id',
              'date',
              'amount_minor',
              'note'
            ]),
            transactionsBefore);
      } finally {
        await rolledBack.close();
      }

      final upgraded = await open();
      try {
        await database.upgradeDatabase(upgraded, 19, AppDatabase.schemaVersion);
        expect(await upgraded.getVersion(), AppDatabase.schemaVersion);
        expect(
            await upgraded.query('category', columns: ['id', 'name', 'type']),
            categoriesBefore);
        expect(
            await upgraded.query('category',
                columns: ['is_archived', 'is_uncategorized']),
            everyElement({'is_archived': 0, 'is_uncategorized': 0}));
        expect(
            await upgraded.query('transaction_log', columns: [
              'id',
              'category_id',
              'account_id',
              'date',
              'amount_minor',
              'note'
            ]),
            transactionsBefore);
        expect(
            await upgraded.query('account',
                columns: ['id', 'balance_minor', 'initial_balance_minor']),
            accountsBefore);
      } finally {
        await upgraded.close();
      }
    });

    test('JSON round trip and v19 upgrade preserve category data', () async {
      final id = await category('Legacy v19');
      final v19 = await databaseFactory.openDatabase(inMemoryDatabasePath,
          options: OpenDatabaseOptions(singleInstance: false));
      addTearDown(v19.close);
      await v19.execute(
          'CREATE TABLE category (id INTEGER PRIMARY KEY, name TEXT, type TEXT)');
      await v19.insert(
          'category', {'id': id, 'name': 'Legacy v19', 'type': 'expense'});
      await database.upgradeDatabase(v19, 19, AppDatabase.schemaVersion);
      expect(
          (await v19.query('category')).single, containsPair('is_archived', 0));

      await categories.deleteCategory(shopping,
          action: CategoryRemoval.archive);
      final originalTx =
          await transaction(await account('Bank', 1000), categoryId: id);
      await categories.deleteCategory(id,
          action: CategoryRemoval.uncategorized);
      final moved = (await transactions.getTransaction(originalTx))!;
      final backup = await BackupService.instance.exportDataToJson();
      await categories.restoreCategory(shopping);
      await BackupService.instance.importDataFromJson(backup);
      expect((await categories.getCategory(shopping))!.isArchived, isTrue);
      expect((await categories.getCategory(moved.categoryId))!.isUncategorized,
          isTrue);
    });
  });
}
