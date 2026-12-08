import 'package:sqflite/sqflite.dart';

import '../database.dart';
import 'transaction_dao.dart';
import '../../../models/category.dart';

enum CategoryRemoval { deleteEmpty, archive, uncategorized, reassign }

typedef CategoryDeletionImpact = ({
  int transactions,
  int totalMinor,
  int splits,
  int budgets,
  int templates,
  int children,
});

extension CategoryDeletionDependencies on CategoryDeletionImpact {
  bool get hasDependencies => transactions + budgets + templates + children > 0;
}

class CategoryDao {
  static const int otherCategoryId = 8;
  final FinancialDatabaseSource _dbProvider;

  CategoryDao({FinancialDatabaseSource? databaseSource})
      : _dbProvider = databaseSource ?? AppDatabase.instance;

  Future<int> insertCategory(Category category) async {
    try {
      final db = await _dbProvider.database;
      return await db.insert('category', category.toMap());
    } catch (e) {
      throw Exception('CategoryDao.insertCategory failed: $e');
    }
  }

  Future<int> updateCategory(Category category) async {
    try {
      final db = await _dbProvider.database;
      return await db.update(
        'category',
        category.toMap(),
        where: 'id = ? AND is_uncategorized = 0 AND is_archived = 0',
        whereArgs: [category.id],
      );
    } catch (e) {
      throw Exception('CategoryDao.updateCategory failed: $e');
    }
  }

  Future<CategoryDeletionImpact> deletionImpact(int id) async {
    final db = await _dbProvider.database;
    return db.transaction((txn) => _impact(txn, id));
  }

  static Future<CategoryDeletionImpact> _impact(
      DatabaseExecutor db, int id) async {
    final transactions = (await db.rawQuery('''
      SELECT COUNT(*) AS count,
        COALESCE(SUM(CASE WHEN parent.id IS NULL THEN entry.amount_minor ELSE 0 END), 0) AS total,
        COUNT(entry.parent_id) AS splits
      FROM transaction_log AS entry
      LEFT JOIN transaction_log AS parent ON parent.id = entry.parent_id
        AND (parent.category_id = ? OR parent.subcategory_id = ?)
      WHERE entry.category_id = ? OR entry.subcategory_id = ?
    ''', [id, id, id, id])).single;
    Future<int> count(String table, String column) async =>
        Sqflite.firstIntValue(await db
            .rawQuery('SELECT COUNT(*) FROM $table WHERE $column = ?', [id]))!;
    return (
      transactions: transactions['count'] as int,
      totalMinor: transactions['total'] as int,
      splits: transactions['splits'] as int,
      budgets: await count('budget', 'category_id'),
      templates: await count('transaction_template', 'category_id'),
      children: await count('category', 'parent_id'),
    );
  }

  Future<int> deleteCategory(
    int id, {
    CategoryRemoval action = CategoryRemoval.deleteEmpty,
    int? destinationId,
    CategoryDeletionImpact? confirmedImpact,
  }) async {
    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final source = await _category(txn, id);
      if (source == null) return 0;
      if (source.isManaged)
        throw StateError('This category is managed by the app.');
      final impact = await _impact(txn, id);
      if (confirmedImpact != null && impact != confirmedImpact) {
        throw StateError(
            'Category usage changed. Review it and confirm again.');
      }
      if (action == CategoryRemoval.archive) {
        return txn.update('category', {'is_archived': 1},
            where: 'id = ?', whereArgs: [id]);
      }
      if (action == CategoryRemoval.deleteEmpty) {
        if (impact.hasDependencies) {
          throw StateError(
              'Choose what to do with the records using this category.');
        }
        return txn.delete('category', where: 'id = ?', whereArgs: [id]);
      }

      if (action == CategoryRemoval.uncategorized && impact.children != 0) {
        throw StateError(
            'Archive this category or choose a new parent for its subcategories.');
      }
      final destination =
          destinationId == null ? null : await _category(txn, destinationId);
      if (action == CategoryRemoval.reassign &&
          (destination == null || !canReassign(source, destination))) {
        throw StateError('Choose an active category with a compatible type.');
      }

      Future<int> targetFor(String type) async {
        final categoryType = switch (type) {
          'income' => 'income',
          'expense' => 'expense',
          _ => 'both',
        };
        if (destination != null && action == CategoryRemoval.reassign) {
          if (destination.type != 'both' &&
              destination.type != categoryType &&
              destination.type != 'person') {
            throw StateError(
                'The destination is incompatible with a dependent record.');
          }
          return destination.id!;
        }
        return _uncategorized(txn, categoryType);
      }

      if (impact.transactions > 0) {
        final columns =
            await txn.rawQuery('PRAGMA table_info(transaction_log)');
        if (columns.any((column) => column['name'] == 'date')) {
          final dates = await txn.query('transaction_log',
              columns: ['date'],
              distinct: true,
              where: 'category_id = ? OR subcategory_id = ?',
              whereArgs: [id, id]);
          await TransactionDao.markMonthlyReportsOutdated(
              txn,
              dates
                  .map((row) => DateTime.parse(row['date'] as String))
                  .toList());
        }
      }

      if (impact.budgets > 0) {
        final target = await targetFor('expense');
        final conflicting = await txn.rawQuery('''
          SELECT 1 FROM budget AS source
          JOIN budget AS destination ON destination.month = source.month
          WHERE source.category_id = ? AND destination.category_id = ? LIMIT 1
        ''', [id, target]);
        if (conflicting.isNotEmpty) {
          throw StateError(
              'Both categories have a budget for the same month. Archive to keep both.');
        }
        await txn.update('budget', {'category_id': target},
            where: 'category_id = ?', whereArgs: [id]);
      }

      for (final (table, where) in [
        ('transaction_log', 'category_id = ? OR subcategory_id = ?'),
        ('transaction_template', 'category_id = ?'),
      ]) {
        final args = table == 'transaction_log' ? [id, id] : [id];
        final types = await txn.query(table,
            columns: ['type'], distinct: true, where: where, whereArgs: args);
        for (final row in types) {
          final type = row['type'] as String;
          final target = await targetFor(type);
          if (table == 'transaction_log') {
            await txn.rawUpdate('''
              UPDATE transaction_log SET category_id = ?, subcategory_id = CASE
                WHEN subcategory_id IN (SELECT id FROM category WHERE parent_id = ?)
                THEN subcategory_id ELSE NULL END
              WHERE ($where) AND type = ?
            ''', [target, id, ...args, type]);
          } else {
            await txn.update(table, {'category_id': target},
                where: '($where) AND type = ?', whereArgs: [...args, type]);
          }
        }
      }

      if (impact.children > 0) {
        await txn.update('category', {'parent_id': destination!.id},
            where: 'parent_id = ?', whereArgs: [id]);
      }
      return txn.delete('category', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<int> restoreCategory(int id) async {
    final db = await _dbProvider.database;
    return db.update('category', {'is_archived': 0},
        where: 'id = ? AND is_archived = 1', whereArgs: [id]);
  }

  static bool canReassign(Category source, Category target) =>
      source.id != target.id &&
      target.parentId == null &&
      !target.isArchived &&
      !target.isManaged &&
      (source.type == target.type ||
          (target.type == 'both' && source.type != 'person'));

  static Future<Category?> _category(DatabaseExecutor db, int id) async {
    final rows = await db.query('category', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Category.fromMap(rows.single);
  }

  static Future<int> _uncategorized(DatabaseExecutor db, String type) async {
    final existing = await db.query('category',
        columns: ['id'],
        where: 'is_uncategorized = 1 AND type = ?',
        whereArgs: [type]);
    if (existing.isNotEmpty) return existing.single['id'] as int;
    return db.insert('category', {
      'name': 'Uncategorized',
      'icon': 'category',
      'color': '757575',
      'is_default': 1,
      'is_uncategorized': 1,
      'type': type,
    });
  }

  Future<Category?> getCategory(int id) async {
    try {
      final db = await _dbProvider.database;
      final maps = await db.query(
        'category',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (maps.isEmpty) return null;
      return Category.fromMap(maps.first);
    } catch (e) {
      throw Exception('CategoryDao.getCategory failed: $e');
    }
  }

  Future<List<Category>> getAllCategories() async {
    try {
      final db = await _dbProvider.database;
      final result = await db.query('category', orderBy: 'id ASC');
      return result.map((json) => Category.fromMap(json)).toList();
    } catch (e) {
      throw Exception('CategoryDao.getAllCategories failed: $e');
    }
  }
}
