import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../database/database.dart';
import 'profile_foundation.dart';

/// A compatibility adapter for existing DAOs. Every SQL operation acquires a
/// lease from the captured immutable context. Unsupported APIs fail closed.
class ProfileBoundDatabaseSource implements FinancialDatabaseSource {
  final ProfileDatabaseManager manager;
  final ProfileSession session;
  final AuthorizedProfileContext context;
  late final Database _bound = _BoundDatabase(manager, session, context);

  ProfileBoundDatabaseSource(this.manager, this.session, this.context);

  /// Diagnostic path of the authorized profile ledger.
  String get profilePath =>
      p.join(manager.root, 'profiles', context.uuid, 'finance.db');

  @override
  Future<Database> get database async {
    if (!session.isCurrent(context)) throw StateError('Profile session revoked');
    return _bound;
  }

  Future<void> close() => manager.close();

  @override
  Future<void> recalculateAllBalances(DatabaseExecutor db) =>
      AppDatabase.instance.recalculateAllBalances(db);
}

class _BoundDatabase implements Database {
  final ProfileDatabaseManager manager;
  final ProfileSession session;
  final AuthorizedProfileContext context;

  _BoundDatabase(this.manager, this.session, this.context);

  @override
  Database get database => this;

  @override
  String get path => p.join(manager.root, 'profiles', context.uuid, 'finance.db');

  @override
  bool get isOpen => session.isCurrent(context);

  @override
  Future<void> close() => throw StateError('Only the profile manager closes its connection');

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action,
          {bool? exclusive}) =>
      manager.withWrite(context, (executor) => action(executor as Transaction));

  @override
  Future<T> readTransaction<T>(Future<T> Function(Transaction txn) action) =>
      throw UnsupportedError('Use a scoped read lease');

  @override
  Future<List<Map<String, Object?>>> query(String table,
          {bool? distinct, List<String>? columns, String? where,
          List<Object?>? whereArgs, String? groupBy, String? having,
          String? orderBy, int? limit, int? offset}) =>
      manager.withRead(context, (lease) => lease.query(table,
          distinct: distinct, columns: columns, where: where,
          whereArgs: whereArgs, groupBy: groupBy, having: having,
          orderBy: orderBy, limit: limit, offset: offset));

  @override
  Future<List<Map<String, Object?>>> rawQuery(String sql,
          [List<Object?>? arguments]) =>
      manager.withRead(context, (lease) => lease.rawQuery(sql, arguments));

  @override
  Future<int> insert(String table, Map<String, Object?> values,
          {String? nullColumnHack, ConflictAlgorithm? conflictAlgorithm}) =>
      manager.withWrite(context, (db) => db.insert(table, values,
          nullColumnHack: nullColumnHack, conflictAlgorithm: conflictAlgorithm));

  @override
  Future<int> update(String table, Map<String, Object?> values,
          {String? where, List<Object?>? whereArgs,
          ConflictAlgorithm? conflictAlgorithm}) =>
      manager.withWrite(context, (db) => db.update(table, values,
          where: where, whereArgs: whereArgs,
          conflictAlgorithm: conflictAlgorithm));

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) =>
      manager.withWrite(context, (db) => db.delete(table,
          where: where, whereArgs: whereArgs));

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) =>
      manager.withWrite(context, (db) => db.rawInsert(sql, arguments));

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) =>
      manager.withWrite(context, (db) => db.rawUpdate(sql, arguments));

  @override
  Future<int> rawDelete(String sql, [List<Object?>? arguments]) =>
      manager.withWrite(context, (db) => db.rawDelete(sql, arguments));

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      manager.withWrite(context, (db) => db.execute(sql, arguments));

  @override
  Batch batch() => throw UnsupportedError('Use a transaction-scoped batch');

  @override
  Future<QueryCursor> rawQueryCursor(String sql, List<Object?>? arguments,
          {int? bufferSize}) =>
      throw UnsupportedError('Cursor requires an explicit scoped lease');

  @override
  Future<QueryCursor> queryCursor(String table,
          {bool? distinct, List<String>? columns, String? where,
          List<Object?>? whereArgs, String? groupBy, String? having,
          String? orderBy, int? limit, int? offset, int? bufferSize}) =>
      throw UnsupportedError('Cursor requires an explicit scoped lease');

  @override
  Future<T> devInvokeMethod<T>(String method, [Object? arguments]) =>
      throw UnsupportedError('Development database methods are unavailable');

  @override
  Future<T> devInvokeSqlMethod<T>(String method, String sql,
          [List<Object?>? arguments]) =>
      throw UnsupportedError('Development database methods are unavailable');
}
