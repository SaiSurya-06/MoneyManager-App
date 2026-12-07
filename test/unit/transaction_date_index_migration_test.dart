import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:money_manager/core/database/database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('v21 adds a usable date index without changing ledger rows', () async {
    final db = await databaseFactory.openDatabase(inMemoryDatabasePath);
    addTearDown(db.close);
    await db.execute('CREATE TABLE transaction_log ('
        'id INTEGER PRIMARY KEY, date TEXT NOT NULL, amount_minor INTEGER NOT NULL)');
    for (final row in [
      {'id': 1, 'date': '2026-11-30', 'amount_minor': 125},
      {'id': 2, 'date': '2026-12-01T10:00:00', 'amount_minor': -50},
      {'id': 3, 'date': '2027-01-01', 'amount_minor': 900},
    ]) {
      await db.insert('transaction_log', row);
    }
    final before = await db.query('transaction_log', orderBy: 'id');

    await AppDatabase.instance.upgradeDatabase(db, 20, 21);
    await AppDatabase.instance.upgradeDatabase(db, 20, 21);

    expect(await db.query('transaction_log', orderBy: 'id'), before);
    final plan = await db.rawQuery('EXPLAIN QUERY PLAN '
        'SELECT * FROM transaction_log WHERE date >= ? AND date < ?',
        ['2026-12-01', '2027-01-01']);
    expect(plan.map((row) => row['detail'].toString()).join(' '),
        contains('transaction_log_date'));
    final december = await db.rawQuery('SELECT SUM(amount_minor) AS total '
        'FROM transaction_log WHERE date >= ? AND date < ?',
        ['2026-12-01', '2027-01-01']);
    expect(december.single['total'], -50);
  });
}
