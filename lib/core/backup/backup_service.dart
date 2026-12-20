import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../data/expense_repository.dart';
import '../data/note_repository.dart';
import '../data/task_repository.dart';
import '../db/app_database.dart';
import '../legacy/legacy_parsers.dart';
import '../model/models.dart';
import '../util/ids.dart';

class BackupException implements Exception {
  BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class BackupSummary {
  const BackupSummary({required this.tasks, required this.expenses, required this.notes, required this.images, this.exportedAt});
  final int tasks, expenses, notes, images;
  final DateTime? exportedAt;
}

/// A validated backup, ready to restore.
class BackupContents {
  BackupContents._(this.json, this.archive, this.summary);
  final Map<String, dynamic> json;
  final Archive archive;
  final BackupSummary summary;
}

/// Zip backups (`backup.json` + `attachments/*`) and the old expenses JSON import.
class BackupService {
  BackupService(this._db, this._files, {Clock clock = systemClock}) : _clock = clock;

  final AppDatabase _db;
  final FileStore _files;
  final Clock _clock;

  static const format = 'student-planner-backup';
  static const formatVersion = 1;

  /// Writes a backup zip into [outDir] and returns it.
  Future<File> export(Directory outDir) async {
    final d = _db.db;
    final tasks = await d.query(TaskRepository.table);
    final expenses = await d.query(ExpenseRepository.table);
    final notes = await d.query(NoteRepository.table);
    final atts = await d.query(NoteRepository.attachmentsTable);
    final now = _clock();
    final json = {
      'format': format,
      'version': formatVersion,
      'exportedAt': now.toUtc().toIso8601String(),
      'tasks': tasks,
      'expenses': expenses,
      'notes': notes,
      'attachments': atts,
    };
    final archive = Archive();
    final bytes = utf8.encode(const JsonEncoder.withIndent(' ').convert(json));
    archive.addFile(ArchiveFile('backup.json', bytes.length, bytes));
    for (final a in atts) {
      final rel = a['relative_path'] as String;
      final f = _files.resolve(rel);
      if (await f.exists()) {
        final data = await f.readAsBytes();
        archive.addFile(ArchiveFile(rel, data.length, data));
      }
    }
    final zip = ZipEncoder().encode(archive);
    final stamp = '${now.year}${_two(now.month)}${_two(now.day)}-${_two(now.hour)}${_two(now.minute)}';
    final out = File(p.join(outDir.path, 'student-planner-backup-$stamp.zip'));
    await out.writeAsBytes(zip, flush: true);
    return out;
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// Parses and validates a backup zip without changing anything.
  BackupContents read(List<int> zipBytes) {
    Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (_) {
      throw BackupException('That file isn\'t a Student Planner backup.');
    }
    final entry = archive.findFile('backup.json');
    if (entry == null) throw BackupException('That file isn\'t a Student Planner backup.');
    Map<String, dynamic> json;
    try {
      json = jsonDecode(utf8.decode(entry.content as List<int>)) as Map<String, dynamic>;
    } catch (_) {
      throw BackupException('The backup is damaged and can\'t be read.');
    }
    if (json['format'] != format) throw BackupException('That file isn\'t a Student Planner backup.');
    final v = json['version'];
    if (v is! int || v > formatVersion) {
      throw BackupException('This backup was made by a newer version of the app. Update the app first.');
    }
    List l(String k) => json[k] is List ? json[k] as List : const [];
    return BackupContents._(
      json,
      archive,
      BackupSummary(
        tasks: l('tasks').length,
        expenses: l('expenses').length,
        notes: l('notes').length,
        images: l('attachments').length,
        exportedAt: DateTime.tryParse(json['exportedAt'] as String? ?? '')?.toLocal(),
      ),
    );
  }

  /// Replaces all data with the backup's contents in one transaction.
  Future<void> restore(BackupContents c) async {
    List<Map<String, Object?>> rows(String k) => [
          for (final r in (c.json[k] as List? ?? const []))
            if (r is Map) Map<String, Object?>.from(r),
        ];
    final tasks = rows('tasks').map(TaskRepository.fromRow).toList();
    final expenses = rows('expenses').map(ExpenseRepository.fromRow).toList();
    final atts = rows('attachments').map(NoteRepository.attachmentFromRow).toList();
    final byNote = <String, List<Attachment>>{};
    for (final a in atts) {
      byNote.putIfAbsent(a.noteId, () => []).add(a);
    }
    final notes = rows('notes').map((r) => NoteRepository.fromRow(r, byNote[r['id']] ?? const [])).toList();

    // Write image files to a staging folder first, then swap folders.
    final attDir = Directory(p.join(_files.root.path, FileStore.attachmentsDir));
    final staging = Directory(p.join(_files.root.path, 'attachments_restore'));
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);
    for (final f in c.archive.files) {
      if (!f.isFile || !f.name.startsWith('${FileStore.attachmentsDir}/')) continue;
      final name = p.basename(f.name);
      if (name.isEmpty || name.contains('..')) continue;
      await File(p.join(staging.path, name)).writeAsBytes(f.content as List<int>);
    }

    await _db.db.transaction((txn) async {
      await txn.delete(NoteRepository.attachmentsTable);
      await txn.delete(NoteRepository.table);
      await txn.delete(TaskRepository.table);
      await txn.delete(ExpenseRepository.table);
      for (final t in tasks) {
        await txn.insert(TaskRepository.table, TaskRepository.toRow(t));
      }
      for (final e in expenses) {
        await txn.insert(ExpenseRepository.table, ExpenseRepository.toRow(e));
      }
      for (final n in notes) {
        await NoteRepository.write(n, txn);
      }
    });
    if (await attDir.exists()) await attDir.delete(recursive: true);
    await staging.rename(attDir.path);
    _db.notify({TaskRepository.table, ExpenseRepository.table, NoteRepository.table, NoteRepository.attachmentsTable});
  }

  /// Parses the old app's exported expenses JSON (an array, or a wrapper object).
  Parsed<Expense> parseExpenseJson(String text) {
    final decoded = tryDecode(text);
    if (decoded == null) throw BackupException('That isn\'t valid JSON.');
    final list = unwrapList(decoded, 'expenses');
    if (list.isEmpty) throw BackupException('No expenses found in that JSON.');
    final parsed = parseLegacyExpenses(list, now: _clock());
    if (parsed.items.isEmpty) throw BackupException('None of the entries look like expenses.');
    return parsed;
  }

  /// Adds [items]; entries whose id already exists are skipped. Returns how many were added.
  Future<int> appendExpenses(List<Expense> items) async {
    var added = 0;
    await _db.db.transaction((txn) async {
      final existing = {
        for (final r in await txn.query(ExpenseRepository.table, columns: ['id'])) r['id'] as String,
      };
      for (final e in items) {
        if (!existing.add(e.id)) continue;
        await txn.insert(ExpenseRepository.table, ExpenseRepository.toRow(e));
        added++;
      }
    });
    _db.notify({ExpenseRepository.table});
    return added;
  }

  Future<void> replaceExpenses(List<Expense> items) async {
    await _db.db.transaction((txn) async {
      await txn.delete(ExpenseRepository.table);
      for (final e in items) {
        await txn.insert(ExpenseRepository.table, ExpenseRepository.toRow(e),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    _db.notify({ExpenseRepository.table});
  }
}
