import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../model/models.dart';
import '../util/dates.dart';
import '../util/ids.dart';

class ExpenseRepository {
  ExpenseRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final AppDatabase _db;
  final Clock _clock;
  static const table = 'expenses';

  /// All expenses, newest first. Archived rows are included; callers filter.
  Stream<List<Expense>> watchAll() => _db.watch({table}, all);

  Stream<Expense?> watch(String id) => _db.watch({table}, () => get(id));

  Future<List<Expense>> all() async {
    final rows = await _db.db
        .query(table, orderBy: 'spent_on DESC, spent_at DESC, created_at DESC');
    return rows.map(fromRow).toList();
  }

  Future<Expense?> get(String id) async {
    final rows = await _db.db.query(table, where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : fromRow(rows.first);
  }

  Future<Expense> create({
    required int amountMinor,
    required ExpenseCategory category,
    String note = '',
    required DateTime spentOn,
  }) async {
    final now = _clock();
    final day = dateOnly(spentOn);
    final e = Expense(
      id: newId(),
      amountMinor: amountMinor,
      category: category,
      note: note.trim(),
      spentAt: _atTime(day, now),
      spentOn: day,
      createdAt: now,
      updatedAt: now,
    );
    await upsert(e);
    return e;
  }

  Future<void> update(Expense e) async {
    final day = dateOnly(e.spentOn);
    final spentAt =
        dateOnly(e.spentAt) == day ? e.spentAt : _atTime(day, e.spentAt);
    await upsert(e.copyWith(
        spentOn: day, spentAt: spentAt, note: e.note.trim(), updatedAt: _clock()));
  }

  Future<void> setArchived(String id, bool archived) async {
    final e = await get(id);
    if (e == null) return;
    await upsert(e.copyWith(archived: archived, updatedAt: _clock()));
  }

  Future<void> upsert(Expense e, {DatabaseExecutor? txn}) async {
    await (txn ?? _db.db)
        .insert(table, toRow(e), conflictAlgorithm: ConflictAlgorithm.replace);
    if (txn == null) _db.notify([table]);
  }

  Future<void> delete(String id) async {
    await _db.db.delete(table, where: 'id = ?', whereArgs: [id]);
    _db.notify([table]);
  }

  Future<void> clear() async {
    await _db.db.delete(table);
    _db.notify([table]);
  }

  static DateTime _atTime(DateTime day, DateTime time) =>
      DateTime(day.year, day.month, day.day, time.hour, time.minute, time.second);

  static Map<String, Object?> toRow(Expense e) => {
        'id': e.id,
        'amount_minor': e.amountMinor,
        'category': e.category.key,
        'note': e.note,
        'spent_at': e.spentAt.millisecondsSinceEpoch,
        'spent_on': dayKey(e.spentOn),
        'archived': e.archived ? 1 : 0,
        'created_at': e.createdAt.millisecondsSinceEpoch,
        'updated_at': e.updatedAt.millisecondsSinceEpoch,
      };

  static Expense fromRow(Map<String, Object?> r) {
    final spentAt = DateTime.fromMillisecondsSinceEpoch(r['spent_at'] as int);
    return Expense(
      id: r['id'] as String,
      amountMinor: r['amount_minor'] as int,
      category: ExpenseCategory.parse(r['category'] as String?),
      note: r['note'] as String? ?? '',
      spentAt: spentAt,
      spentOn: parseDayKey(r['spent_on'] as String?) ?? dateOnly(spentAt),
      archived: (r['archived'] as int? ?? 0) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
    );
  }
}
