import 'dart:async';

import 'package:sqflite/sqflite.dart';

/// Numbered schema steps. Step N upgrades a database from version N to N+1.
/// Never edit a shipped step; append a new one.
const List<List<String>> kMigrations = [
  // 0 → 1
  [
    '''CREATE TABLE tasks(
      id TEXT PRIMARY KEY, title TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
      due_on TEXT, course TEXT NOT NULL DEFAULT '', priority INTEGER NOT NULL,
      status INTEGER NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL,
      completed_at INTEGER)''',
    '''CREATE TABLE expenses(
      id TEXT PRIMARY KEY, amount_minor INTEGER NOT NULL, category TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '', spent_at INTEGER NOT NULL, spent_on TEXT NOT NULL,
      archived INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL)''',
    '''CREATE TABLE notes(
      id TEXT PRIMARY KEY, title TEXT NOT NULL, body_delta TEXT NOT NULL,
      plain_text TEXT NOT NULL, tags TEXT NOT NULL DEFAULT '[]',
      pinned INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL,
      updated_at INTEGER NOT NULL)''',
    '''CREATE TABLE note_attachments(
      id TEXT PRIMARY KEY,
      note_id TEXT NOT NULL REFERENCES notes(id) ON DELETE CASCADE,
      relative_path TEXT NOT NULL, width INTEGER, height INTEGER,
      created_at INTEGER NOT NULL)''',
    'CREATE INDEX idx_tasks_due ON tasks(due_on)',
    'CREATE INDEX idx_expenses_day ON expenses(spent_on)',
    'CREATE INDEX idx_attachments_note ON note_attachments(note_id)',
  ],
];

int get kSchemaVersion => kMigrations.length;

class AppDatabase {
  AppDatabase._(this.db);

  final Database db;
  final _changes = StreamController<String>.broadcast();

  static Future<AppDatabase> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: kSchemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, version) => _migrate(db, 0, version),
        onUpgrade: _migrate,
      ),
    );
    return AppDatabase._(db);
  }

  static Future<void> _migrate(Database db, int from, int to) async {
    for (var v = from; v < to; v++) {
      final batch = db.batch();
      for (final sql in kMigrations[v]) {
        batch.execute(sql);
      }
      await batch.commit(noResult: true);
    }
  }

  /// Emits a table name whenever that table changes.
  Stream<String> get changes => _changes.stream;

  void notify(Iterable<String> tables) {
    for (final t in tables) {
      _changes.add(t);
    }
  }

  /// A stream that runs [query] now and again after every change to [tables].
  Stream<T> watch<T>(Set<String> tables, Future<T> Function() query) {
    late StreamController<T> c;
    StreamSubscription<String>? sub;
    var pending = false;
    var running = false;

    Future<void> run() async {
      if (running) {
        pending = true;
        return;
      }
      running = true;
      do {
        pending = false;
        try {
          final v = await query();
          if (!c.isClosed) c.add(v);
        } catch (e, s) {
          if (!c.isClosed) c.addError(e, s);
        }
      } while (pending && !c.isClosed);
      running = false;
    }

    c = StreamController<T>(
      onListen: () {
        sub = changes.where(tables.contains).listen((_) => run());
        run();
      },
      onCancel: () => sub?.cancel(),
    );
    return c.stream;
  }

  Future<void> close() async {
    await _changes.close();
    await db.close();
  }
}
