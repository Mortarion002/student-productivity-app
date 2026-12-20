import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../data/expense_repository.dart';
import '../data/note_repository.dart';
import '../data/task_repository.dart';
import '../db/app_database.dart';
import '../model/models.dart';
import '../util/ids.dart';
import 'legacy_parsers.dart';

class LegacyImportReport {
  LegacyImportReport({
    this.tasks = 0,
    this.expenses = 0,
    this.notes = 0,
    this.images = 0,
    this.skipped = 0,
    this.missingImages = 0,
    this.theme,
    this.found = false,
  });

  int tasks, expenses, notes, images, skipped, missingImages;
  ThemeMode? theme;
  bool found;

  @override
  String toString() =>
      'found=$found tasks=$tasks expenses=$expenses notes=$notes images=$images '
      'skipped=$skipped missingImages=$missingImages theme=$theme';
}

/// One-time import of the Expo app's AsyncStorage data (the `RKStorage` SQLite
/// file, table `catalystLocalStorage(key, value)`). Reads only; RKStorage is
/// left untouched as a safety net. Images are copied into the attachments folder.
class LegacyImporter {
  LegacyImporter({
    required this.db,
    required this.files,
    required this.factory,
    required this.rkStoragePath,
    Clock clock = systemClock,
  }) : _clock = clock;

  final AppDatabase db;
  final FileStore files;
  final DatabaseFactory factory;
  final String rkStoragePath;
  final Clock _clock;

  static const keys = [
    'expenses-storage-v1',
    'expenses-storage',
    'task-store-v1',
    'notes',
    'student_theme_v1',
    'app-settings-theme-v2',
  ];

  Future<Map<String, String>> _readKeys() async {
    if (!await File(rkStoragePath).exists()) return const {};
    final legacy = await factory.openDatabase(rkStoragePath,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false));
    try {
      final rows = await legacy.query('catalystLocalStorage',
          columns: ['key', 'value'],
          where: 'key IN (${List.filled(keys.length, '?').join(',')})',
          whereArgs: keys);
      return {for (final r in rows) r['key'] as String: (r['value'] as String?) ?? ''};
    } finally {
      await legacy.close();
    }
  }

  /// Runs the import. Records whose ids already exist are overwritten with the
  /// legacy values, so running twice gives the same result.
  Future<LegacyImportReport> run() async {
    final report = LegacyImportReport();
    Map<String, String> kv;
    try {
      kv = await _readKeys();
    } catch (e) {
      debugPrint('Legacy import: cannot read RKStorage: $e');
      return report;
    }
    if (kv.isEmpty) return report;
    report.found = true;
    final now = _clock();

    final e1 = parseLegacyExpenses(unwrapList(tryDecode(kv['expenses-storage-v1']), 'expenses'), now: now);
    final e2 = parseLegacyExpenses(unwrapList(tryDecode(kv['expenses-storage']), 'expenses'), now: now);
    final expenses = mergeExpenses(e1.items, e2.items);
    final tasks = parseLegacyTasks(unwrapList(tryDecode(kv['task-store-v1']), 'tasks'), now: now);
    final legacyNotes = parseLegacyNotes(unwrapList(tryDecode(kv['notes']), 'notes'), now: now);
    report.skipped = e1.skipped + e2.skipped + tasks.skipped + legacyNotes.skipped;
    report.theme = parseLegacyTheme(v1: kv['student_theme_v1'], v2: kv['app-settings-theme-v2']);

    // Copy images first, so notes only reference files that exist.
    final notes = <Note>[];
    final dir = await files.attachmentsDirectory();
    for (final ln in legacyNotes.items) {
      final mapped = <String, Attachment>{};
      Future<Attachment?> copy(String uri) async {
        if (mapped.containsKey(uri)) return mapped[uri];
        final src = File(_uriToPath(uri));
        if (!await src.exists()) {
          report.missingImages++;
          return null;
        }
        final id = newId();
        final ext = p.extension(src.path).isEmpty ? '.jpg' : p.extension(src.path).toLowerCase();
        await src.copy(p.join(dir.path, '$id$ext'));
        final a = Attachment(
          id: id,
          noteId: ln.note.id,
          relativePath: '${FileStore.attachmentsDir}/$id$ext',
          createdAt: ln.note.createdAt,
        );
        mapped[uri] = a;
        report.images++;
        return a;
      }

      final inHtml = RegExp(r'''<img[^>]*?src\s*=\s*["']([^"']+)["']''', caseSensitive: false)
          .allMatches(ln.html)
          .map((m) => m.group(1)!)
          .toList();
      for (final uri in {...inHtml, ...ln.imageUris}) {
        await copy(uri);
      }
      final delta = legacyHtmlToDelta(ln.html, (src) => mapped[src]?.relativePath);
      notes.add(ln.note.copyWith(
        bodyDelta: delta,
        plainText: deltaPlainText(delta),
        attachments: mapped.values.toList(),
      ));
    }

    await db.db.transaction((txn) async {
      for (final t in tasks.items) {
        await txn.insert(TaskRepository.table, TaskRepository.toRow(t),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final e in expenses) {
        await txn.insert(ExpenseRepository.table, ExpenseRepository.toRow(e),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      for (final n in notes) {
        await NoteRepository.write(n, txn);
      }
    });
    db.notify({TaskRepository.table, ExpenseRepository.table, NoteRepository.table, NoteRepository.attachmentsTable});

    report
      ..tasks = tasks.items.length
      ..expenses = expenses.length
      ..notes = notes.length;
    return report;
  }

  static String _uriToPath(String uri) {
    if (uri.startsWith('file://')) {
      try {
        return Uri.parse(uri).toFilePath();
      } catch (_) {
        return Uri.decodeFull(uri.substring('file://'.length));
      }
    }
    return uri;
  }
}
