import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:student_planner/core/data/expense_repository.dart';
import 'package:student_planner/core/data/note_repository.dart';
import 'package:student_planner/core/data/task_repository.dart';
import 'package:student_planner/core/db/app_database.dart';
import 'package:student_planner/core/legacy/legacy_importer.dart';
import 'package:student_planner/core/legacy/legacy_parsers.dart';
import 'package:student_planner/core/model/models.dart';

import '../helpers.dart';

final now = DateTime(2026, 12, 20, 10);

void main() {
  group('parsers', () {
    test('unwrapList handles zustand wrapper, plain object and bare array', () {
      expect(unwrapList({'state': {'tasks': [1, 2]}, 'version': 0}, 'tasks'), [1, 2]);
      expect(unwrapList({'tasks': [1]}, 'tasks'), [1]);
      expect(unwrapList([1, 2, 3], 'tasks'), [1, 2, 3]);
      expect(unwrapList('nope', 'tasks'), isEmpty);
      expect(unwrapList(null, 'tasks'), isEmpty);
    });

    test('expenses: rupees to paise, local day, garbage skipped', () {
      final r = parseLegacyExpenses([
        {'id': 'a', 'amount': 120.5, 'category': 'Food', 'note': ' Lunch ', 'date': '2026-12-19T18:40:00.000Z', 'createdAt': '2026-12-19T18:40:00.000Z'},
        {'id': 'b', 'amount': '45', 'category': 'Weird', 'date': '2026-12-01T05:00:00.000Z'},
        {'id': 'c', 'amount': 'abc'},
        'garbage',
        {'id': 'd', 'amount': -5},
      ], now: now);
      expect(r.items, hasLength(2));
      expect(r.skipped, 3);
      final a = r.items.first;
      expect(a.amountMinor, 12050);
      expect(a.category, ExpenseCategory.food);
      expect(a.note, 'Lunch');
      final local = DateTime.parse('2026-12-19T18:40:00.000Z').toLocal();
      expect(a.spentOn, DateTime(local.year, local.month, local.day));
      expect(r.items[1].category, ExpenseCategory.other);
    });

    test('merge expenses keeps the newer copy', () {
      final older = parseLegacyExpenses([
        {'id': 'x', 'amount': 10, 'date': '2026-12-01T00:00:00Z', 'updatedAt': '2026-12-01T00:00:00Z'},
      ], now: now).items;
      final newer = parseLegacyExpenses([
        {'id': 'x', 'amount': 20, 'date': '2026-12-01T00:00:00Z', 'updatedAt': '2026-12-02T00:00:00Z'},
        {'id': 'y', 'amount': 5, 'date': '2026-12-01T00:00:00Z'},
      ], now: now).items;
      final m = mergeExpenses(older, newer);
      expect(m, hasLength(2));
      expect(m.firstWhere((e) => e.id == 'x').amountMinor, 2000);
    });

    test('tasks map status and priority strings', () {
      final r = parseLegacyTasks([
        {'id': '1', 'title': 'Essay', 'status': 'in-progress', 'priority': 'high', 'dueDate': '2026-12-22T00:00:00.000Z', 'course': 'ENG', 'createdAt': '2026-12-01T00:00:00Z'},
        {'id': '2', 'title': 'Read', 'status': 'done'},
        {'id': '3', 'title': ''},
      ], now: now);
      expect(r.items, hasLength(2));
      expect(r.skipped, 1);
      expect(r.items[0].status, TaskStatus.inProgress);
      expect(r.items[0].priority, Priority.high);
      expect(r.items[0].course, 'ENG');
      expect(r.items[0].dueOn, isNotNull);
      expect(r.items[1].status, TaskStatus.done);
      expect(r.items[1].priority, Priority.medium);
      expect(r.items[1].completedAt, isNotNull);
    });

    test('html to delta keeps formatting, maps images, drops placeholder', () {
      final delta = legacyHtmlToDelta(
        '<p><b>Bold</b> and <i>italic</i></p><ul><li>one</li></ul>'
        '<img src="file:///data/files/notes/a.jpg" style="max-width:100%"/>'
        '<p>$legacyImagePlaceholder</p><img src="file:///gone.jpg">',
        (src) => src.endsWith('a.jpg') ? 'attachments/new.jpg' : null,
      );
      final ops = jsonDecode(delta) as List;
      expect(ops.any((o) => o['insert'] == 'Bold' && o['attributes']?['bold'] == true), isTrue);
      expect(ops.any((o) => o['insert'] is Map && o['insert']['image'] == 'attachments/new.jpg'), isTrue);
      expect(delta.contains('gone.jpg'), isFalse);
      expect(delta.contains('Image attached'), isFalse);
      expect((ops.last['insert'] as String).endsWith('\n'), isTrue);
      expect(deltaPlainText(delta), contains('Bold and italic'));
    });

    test('plain text body becomes a single paragraph', () {
      final delta = legacyHtmlToDelta('just text', (_) => null);
      expect(jsonDecode(delta), [
        {'insert': 'just text\n'}
      ]);
    });

    test('theme: v2 wins, v1 fallback', () {
      expect(parseLegacyTheme(v2: 'dark'), ThemeMode.dark);
      expect(parseLegacyTheme(v1: '{"state":{"dark":true}}', v2: 'light'), ThemeMode.light);
      expect(parseLegacyTheme(v1: '{"state":{"dark":true,"accent":"#3751FF"},"version":0}'), ThemeMode.dark);
      expect(parseLegacyTheme(), isNull);
    });
  });

  group('importer end to end', () {
    late AppDatabase db;
    late FileStore files;
    late Directory legacyDir;
    late String rkPath;

    setUp(() async {
      db = await openTestDb();
      files = await tempFileStore();
      legacyDir = await Directory.systemTemp.createTemp('rk_');
      rkPath = p.join(legacyDir.path, 'RKStorage');
      final img = File(p.join(legacyDir.path, 'files', 'notes', 'pic.jpg'))
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3]);
      final imgUri = Uri.file(img.path).toString();

      final rk = await databaseFactoryFfi.openDatabase(rkPath);
      await rk.execute('CREATE TABLE catalystLocalStorage (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
      Future<void> put(String k, Object v) =>
          rk.insert('catalystLocalStorage', {'key': k, 'value': v is String ? v : jsonEncode(v)});
      await put('task-store-v1', {
        'state': {
          'tasks': [
            {'id': 't1', 'title': 'Lab report', 'priority': 'high', 'status': 'todo', 'createdAt': '2026-12-01T00:00:00Z'},
            {'id': 't2', 'title': 'Read ch. 4', 'priority': 'low', 'status': 'done', 'createdAt': '2026-12-02T00:00:00Z'},
          ]
        },
        'version': 0,
      });
      await put('expenses-storage-v1', {
        'state': {
          'expenses': [
            {'id': 'e1', 'amount': 120, 'category': 'Food', 'date': '2026-12-10T08:00:00Z', 'createdAt': '2026-12-10T08:00:00Z'},
          ]
        },
        'version': 0,
      });
      await put('expenses-storage', [
        {'id': 'e1', 'amount': 999, 'category': 'Food', 'date': '2026-12-10T08:00:00Z', 'createdAt': '2026-12-10T08:00:00Z', 'updatedAt': '2026-12-01T00:00:00Z'},
        {'id': 'e2', 'amount': 35.5, 'category': 'Transport', 'date': '2026-12-11T08:00:00Z', 'createdAt': '2026-12-11T08:00:00Z'},
      ]);
      await put('notes', [
        {
          'id': 'n1',
          'title': 'Lecture',
          'body': '<p>Mitochondria</p><img src="$imgUri"><p>$legacyImagePlaceholder</p>',
          'attachments': [
            {'id': 'a1', 'uri': imgUri, 'mimeType': 'image/jpeg', 'createdAt': '2026-12-03T00:00:00Z'},
            {'id': 'a2', 'uri': 'file:///missing.jpg', 'mimeType': 'image/jpeg', 'createdAt': '2026-12-03T00:00:00Z'},
          ],
          'createdAt': '2026-12-03T00:00:00Z',
          'updatedAt': '2026-12-04T00:00:00Z',
          'pinned': true,
        }
      ]);
      await put('app-settings-theme-v2', 'dark');
      await rk.close();
    });

    tearDown(() async {
      await db.close();
    });

    LegacyImporter importer() =>
        LegacyImporter(db: db, files: files, factory: databaseFactoryFfi, rkStoragePath: rkPath, clock: () => now);

    test('imports everything and copies images', () async {
      final report = await importer().run();
      expect(report.found, isTrue);
      expect(report.tasks, 2);
      expect(report.expenses, 2);
      expect(report.notes, 1);
      expect(report.images, 1);
      expect(report.missingImages, 1);
      expect(report.theme, ThemeMode.dark);

      final tasks = await TaskRepository(db).all();
      expect(tasks.map((t) => t.id).toSet(), {'t1', 't2'});
      final expenses = await ExpenseRepository(db).all();
      expect(expenses.firstWhere((e) => e.id == 'e1').amountMinor, 12000, reason: 'newer copy wins');
      expect(expenses.firstWhere((e) => e.id == 'e2').amountMinor, 3550);

      final note = (await NoteRepository(db, files).get('n1'))!;
      expect(note.pinned, isTrue);
      expect(note.attachments, hasLength(1));
      expect(files.resolve(note.attachments.single.relativePath).existsSync(), isTrue);
      expect(note.bodyDelta, contains(note.attachments.single.relativePath));
      expect(note.plainText, contains('Mitochondria'));
      expect(note.plainText, isNot(contains('Image attached')));

      expect(File(rkPath).existsSync(), isTrue, reason: 'RKStorage left in place');
    });

    test('running twice gives the same rows', () async {
      await importer().run();
      await importer().run();
      expect(await TaskRepository(db).all(), hasLength(2));
      expect(await ExpenseRepository(db).all(), hasLength(2));
      expect(await NoteRepository(db, files).all(), hasLength(1));
    });

    test('no RKStorage means nothing to do', () async {
      final r = await LegacyImporter(
              db: db, files: files, factory: databaseFactoryFfi, rkStoragePath: p.join(legacyDir.path, 'none'))
          .run();
      expect(r.found, isFalse);
    });
  });
}
