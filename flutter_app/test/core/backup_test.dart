import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_planner/core/backup/backup_service.dart';
import 'package:student_planner/core/data/expense_repository.dart';
import 'package:student_planner/core/data/note_repository.dart';
import 'package:student_planner/core/data/task_repository.dart';
import 'package:student_planner/core/db/app_database.dart';
import 'package:student_planner/core/model/models.dart';

import '../helpers.dart';

void main() {
  late AppDatabase db;
  late FileStore files;
  final clock = FakeClock(DateTime(2026, 12, 20, 9));

  setUp(() async {
    db = await openTestDb();
    files = await tempFileStore();
  });
  tearDown(() => db.close());

  test('export then restore round-trips rows and images', () async {
    final tasks = TaskRepository(db, clock: clock.call);
    final expenses = ExpenseRepository(db, clock: clock.call);
    final notes = NoteRepository(db, files, clock: clock.call);
    await tasks.create(title: 'Essay', course: 'ENG', dueOn: DateTime(2026, 12, 24));
    await expenses.create(amountMinor: 4550, category: ExpenseCategory.books, spentOn: DateTime(2026, 12, 18));
    final dir = await files.attachmentsDirectory();
    File('${dir.path}/img.jpg').writeAsBytesSync([9, 8, 7]);
    final draft = notes.newDraft();
    await notes.save(draft.copyWith(title: 'Bio', attachments: [
      Attachment(id: 'a', noteId: draft.id, relativePath: 'attachments/img.jpg', createdAt: clock.now),
    ]));

    final svc = BackupService(db, files, clock: clock.call);
    final out = await svc.export(await Directory.systemTemp.createTemp('bk_'));
    final bytes = await out.readAsBytes();

    // Wipe everything, including files.
    await tasks.clear();
    await expenses.clear();
    await notes.clear();
    expect(File('${dir.path}/img.jpg').existsSync(), isFalse);

    final contents = svc.read(bytes);
    expect(contents.summary.tasks, 1);
    expect(contents.summary.images, 1);
    await svc.restore(contents);

    expect((await tasks.all()).single.course, 'ENG');
    expect((await expenses.all()).single.amountMinor, 4550);
    final n = (await notes.all()).single;
    expect(n.title, 'Bio');
    expect(files.resolve(n.attachments.single.relativePath).readAsBytesSync(), [9, 8, 7]);
  });

  test('rejects files that are not backups', () {
    final svc = BackupService(db, files);
    expect(() => svc.read([1, 2, 3]), throwsA(isA<BackupException>()));
    final a = Archive()..addFile(ArchiveFile('other.txt', 1, [65]));
    expect(() => svc.read(ZipEncoder().encode(a)), throwsA(isA<BackupException>()));
  });

  group('expense JSON import', () {
    const json = '[{"id":"x","amount":100,"category":"Food","date":"2026-12-01T10:00:00Z","createdAt":"2026-12-01T10:00:00Z"},'
        '{"id":"y","amount":20.25,"category":"Snacks","date":"2026-12-02T10:00:00Z"},"junk"]';

    test('parse reports skipped entries', () {
      final r = BackupService(db, files).parseExpenseJson(json);
      expect(r.items, hasLength(2));
      expect(r.skipped, 1);
      expect(() => BackupService(db, files).parseExpenseJson('not json'), throwsA(isA<BackupException>()));
      expect(() => BackupService(db, files).parseExpenseJson('[]'), throwsA(isA<BackupException>()));
    });

    test('append skips existing ids, replace swaps everything', () async {
      final repo = ExpenseRepository(db, clock: clock.call);
      final svc = BackupService(db, files);
      final mine = await repo.create(amountMinor: 1, category: ExpenseCategory.other, spentOn: clock.now);
      final items = svc.parseExpenseJson(json).items;

      expect(await svc.appendExpenses(items), 2);
      expect(await svc.appendExpenses(items), 0);
      expect(await repo.all(), hasLength(3));

      await svc.replaceExpenses(items);
      final all = await repo.all();
      expect(all, hasLength(2));
      expect(all.any((e) => e.id == mine.id), isFalse);
    });
  });
}
