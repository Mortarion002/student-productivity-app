import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../model/models.dart';
import '../util/dates.dart';
import '../util/ids.dart';

class TaskRepository {
  TaskRepository(this._db, {Clock clock = systemClock}) : _clock = clock;

  final AppDatabase _db;
  final Clock _clock;
  static const table = 'tasks';

  Stream<List<Task>> watchAll() => _db.watch({table}, all);

  Stream<Task?> watch(String id) => _db.watch({table}, () => get(id));

  Future<List<Task>> all() async {
    final rows = await _db.db.query(table, orderBy: 'created_at DESC');
    return rows.map(fromRow).toList();
  }

  Future<Task?> get(String id) async {
    final rows = await _db.db.query(table, where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : fromRow(rows.first);
  }

  Future<Task> create({
    required String title,
    String description = '',
    DateTime? dueOn,
    String course = '',
    Priority priority = Priority.medium,
    TaskStatus status = TaskStatus.todo,
  }) async {
    final now = _clock();
    final t = Task(
      id: newId(),
      title: title.trim(),
      description: description.trim(),
      dueOn: dueOn == null ? null : dateOnly(dueOn),
      course: course.trim(),
      priority: priority,
      status: status,
      createdAt: now,
      updatedAt: now,
      completedAt: status == TaskStatus.done ? now : null,
    );
    await upsert(t);
    return t;
  }

  Future<void> update(Task t) async {
    final prev = await get(t.id);
    final now = _clock();
    DateTime? completed = t.completedAt;
    if (t.isDone && (prev == null || !prev.isDone)) completed = now;
    if (!t.isDone) completed = null;
    await upsert(t.copyWith(updatedAt: now, completedAt: () => completed));
  }

  Future<void> setDone(String id, bool done) async {
    final t = await get(id);
    if (t == null) return;
    await update(t.copyWith(status: done ? TaskStatus.done : TaskStatus.todo));
  }

  Future<void> upsert(Task t, {DatabaseExecutor? txn}) async {
    await (txn ?? _db.db)
        .insert(table, toRow(t), conflictAlgorithm: ConflictAlgorithm.replace);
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

  static Map<String, Object?> toRow(Task t) => {
        'id': t.id,
        'title': t.title,
        'description': t.description,
        'due_on': t.dueOn == null ? null : dayKey(t.dueOn!),
        'course': t.course,
        'priority': t.priority.index,
        'status': t.status.index,
        'created_at': t.createdAt.millisecondsSinceEpoch,
        'updated_at': t.updatedAt.millisecondsSinceEpoch,
        'completed_at': t.completedAt?.millisecondsSinceEpoch,
      };

  static Task fromRow(Map<String, Object?> r) => Task(
        id: r['id'] as String,
        title: r['title'] as String,
        description: r['description'] as String? ?? '',
        dueOn: parseDayKey(r['due_on'] as String?),
        course: r['course'] as String? ?? '',
        priority: Priority.values[(r['priority'] as int).clamp(0, 2)],
        status: TaskStatus.values[(r['status'] as int).clamp(0, 2)],
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
        completedAt: r['completed_at'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(r['completed_at'] as int),
      );
}
