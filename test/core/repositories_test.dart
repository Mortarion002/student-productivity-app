import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:student_planner/core/data/expense_repository.dart';
import 'package:student_planner/core/data/note_repository.dart';
import 'package:student_planner/core/data/task_repository.dart';
import 'package:student_planner/core/db/app_database.dart';
import 'package:student_planner/core/model/models.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late FakeClock clock;

  setUp(() async {
    db = await openTestDb();
    clock = FakeClock(DateTime(2026, 12, 20, 9, 30));
  });
  tearDown(() => db.close());

  group('TaskRepository', () {
    test('create, update, done timestamps, delete', () async {
      final repo = TaskRepository(db, clock: clock.call);
      final t = await repo.create(
          title: '  Essay  ', dueOn: DateTime(2026, 12, 22, 15), course: 'ENG');
      expect(t.title, 'Essay');
      expect(t.dueOn, DateTime(2026, 12, 22));
      expect((await repo.get(t.id))!.course, 'ENG');

      clock.advance(const Duration(hours: 1));
      await repo.setDone(t.id, true);
      final done = (await repo.get(t.id))!;
      expect(done.isDone, isTrue);
      expect(done.completedAt, clock.now);

      await repo.setDone(t.id, false);
      expect((await repo.get(t.id))!.completedAt, isNull);

      await repo.delete(t.id);
      expect(await repo.get(t.id), isNull);
    });

    test('watchAll emits on every change', () async {
      final repo = TaskRepository(db, clock: clock.call);
      final seen = <int>[];
      final sub = repo.watchAll().listen((l) => seen.add(l.length));
      await pumpEventQueue();
      await repo.create(title: 'a');
      await pumpEventQueue();
      await repo.create(title: 'b');
      await pumpEventQueue();
      await repo.clear();
      await pumpEventQueue();
      await sub.cancel();
      expect(seen, [0, 1, 2, 0]);
    });
  });

  group('ExpenseRepository', () {
    test('stores paise and local day, archive toggles', () async {
      final repo = ExpenseRepository(db, clock: clock.call);
      final e = await repo.create(
          amountMinor: 12550,
          category: ExpenseCategory.food,
          note: ' Lunch ',
          spentOn: DateTime(2026, 12, 19));
      final got = (await repo.get(e.id))!;
      expect(got.amountMinor, 12550);
      expect(got.spentOn, DateTime(2026, 12, 19));
      expect(got.spentAt.hour, 9);
      expect(got.note, 'Lunch');

      await repo.setArchived(e.id, true);
      expect((await repo.get(e.id))!.archived, isTrue);

      await repo.update(got.copyWith(spentOn: DateTime(2026, 12, 1)));
      final moved = (await repo.get(e.id))!;
      expect(moved.spentOn, DateTime(2026, 12, 1));
      expect(moved.spentAt.day, 1);
    });

    test('orders newest day first', () async {
      final repo = ExpenseRepository(db, clock: clock.call);
      await repo.create(
          amountMinor: 1, category: ExpenseCategory.other, spentOn: DateTime(2026, 12, 1));
      await repo.create(
          amountMinor: 2, category: ExpenseCategory.other, spentOn: DateTime(2026, 12, 15));
      final all = await repo.all();
      expect(all.map((e) => e.amountMinor), [2, 1]);
    });
  });

  group('NoteRepository', () {
    test('saves attachments and deletes removed files', () async {
      final files = await tempFileStore();
      final repo = NoteRepository(db, files, clock: clock.call);
      final dir = await files.attachmentsDirectory();
      final f1 = File('${dir.path}/a.jpg')..writeAsBytesSync([1]);
      final f2 = File('${dir.path}/b.jpg')..writeAsBytesSync([2]);

      var n = repo.newDraft().copyWith(title: 'Bio', plainText: 'cells');
      Attachment att(String id, String file) => Attachment(
          id: id, noteId: n.id, relativePath: 'attachments/$file', createdAt: clock.now);
      n = await repo.save(n.copyWith(attachments: [att('1', 'a.jpg'), att('2', 'b.jpg')]));
      expect((await repo.get(n.id))!.attachments, hasLength(2));

      await repo.save(n.copyWith(attachments: [att('2', 'b.jpg')]));
      expect(f1.existsSync(), isFalse);
      expect(f2.existsSync(), isTrue);

      await repo.delete(n.id);
      expect(f2.existsSync(), isFalse);
      expect(await repo.get(n.id), isNull);
      final rows = await db.db.query(NoteRepository.attachmentsTable);
      expect(rows, isEmpty);
    });

    test('pinned notes sort first, tags round-trip', () async {
      final repo = NoteRepository(db, await tempFileStore(), clock: clock.call);
      final a = await repo.save(repo.newDraft().copyWith(title: 'A', tags: ['x', 'y']));
      clock.advance(const Duration(minutes: 1));
      await repo.save(repo.newDraft().copyWith(title: 'B'));
      await repo.setPinned(a.id, true);
      final all = await repo.all();
      expect(all.first.title, 'A');
      expect(all.first.tags, ['x', 'y']);
    });
  });

  test('schema version matches migration count', () async {
    final v = (await db.db.rawQuery('PRAGMA user_version')).first.values.first;
    expect(v, kSchemaVersion);
  });
}
