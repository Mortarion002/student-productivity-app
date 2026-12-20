import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../model/models.dart';
import '../util/ids.dart';

/// Where attachment files live. [root] is the app documents directory; stored
/// paths are relative to it so backups stay portable.
class FileStore {
  FileStore(this.root);
  final Directory root;

  static const attachmentsDir = 'attachments';

  File resolve(String relativePath) => File(p.join(root.path, relativePath));

  Future<Directory> attachmentsDirectory() async =>
      Directory(p.join(root.path, attachmentsDir)).create(recursive: true);

  Future<void> deleteQuietly(String relativePath) async {
    try {
      final f = resolve(relativePath);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}

class NoteRepository {
  NoteRepository(this._db, this.files, {Clock clock = systemClock})
      : _clock = clock;

  final AppDatabase _db;
  final FileStore files;
  final Clock _clock;
  static const table = 'notes';
  static const attachmentsTable = 'note_attachments';
  static const _tables = {table, attachmentsTable};

  Stream<List<Note>> watchAll() => _db.watch(_tables, all);

  Stream<Note?> watch(String id) => _db.watch(_tables, () => get(id));

  Future<List<Note>> all() async {
    final rows = await _db.db
        .query(table, orderBy: 'pinned DESC, updated_at DESC');
    final att = await _db.db.query(attachmentsTable, orderBy: 'created_at');
    final byNote = <String, List<Attachment>>{};
    for (final r in att) {
      final a = attachmentFromRow(r);
      byNote.putIfAbsent(a.noteId, () => []).add(a);
    }
    return rows
        .map((r) => fromRow(r, byNote[r['id']] ?? const []))
        .toList();
  }

  Future<Note?> get(String id) async {
    final rows = await _db.db.query(table, where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final att = await _db.db.query(attachmentsTable,
        where: 'note_id = ?', whereArgs: [id], orderBy: 'created_at');
    return fromRow(rows.first, att.map(attachmentFromRow).toList());
  }

  /// Creates or updates [note] and makes its attachment set exactly
  /// [note.attachments]; files of removed attachments are deleted.
  Future<Note> save(Note note) async {
    final existing = await get(note.id);
    final saved = note.copyWith(updatedAt: _clock());
    await _db.db.transaction((txn) => write(saved, txn));
    _db.notify(_tables);
    if (existing != null) {
      final keep = saved.attachments.map((a) => a.relativePath).toSet();
      for (final a in existing.attachments) {
        if (!keep.contains(a.relativePath)) await files.deleteQuietly(a.relativePath);
      }
    }
    return saved;
  }

  /// Writes the note row and its attachments inside [txn] without notifying.
  static Future<void> write(Note note, DatabaseExecutor txn) async {
    await txn.insert(table, toRow(note),
        conflictAlgorithm: ConflictAlgorithm.replace);
    await txn.delete(attachmentsTable, where: 'note_id = ?', whereArgs: [note.id]);
    for (final a in note.attachments) {
      await txn.insert(attachmentsTable, attachmentToRow(a),
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  Future<void> setPinned(String id, bool pinned) async {
    final n = await get(id);
    if (n == null) return;
    await _db.db.update(table, {'pinned': pinned ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    _db.notify(_tables);
  }

  /// Deletes the note. With [keepFiles] the image files stay on disk so an
  /// undo can restore the note with [save]; call [deleteFiles] later.
  Future<void> delete(String id, {bool keepFiles = false}) async {
    final n = await get(id);
    await _db.db.delete(table, where: 'id = ?', whereArgs: [id]);
    _db.notify(_tables);
    if (n != null && !keepFiles) await deleteFiles(n);
  }

  Future<void> deleteFiles(Note n) async {
    for (final a in n.attachments) {
      await files.deleteQuietly(a.relativePath);
    }
  }

  Future<void> clear() async {
    await _db.db.delete(attachmentsTable);
    await _db.db.delete(table);
    _db.notify(_tables);
    final dir = Directory(p.join(files.root.path, FileStore.attachmentsDir));
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Note newDraft() {
    final now = _clock();
    return Note(
      id: newId(),
      title: '',
      bodyDelta: emptyDelta,
      plainText: '',
      createdAt: now,
      updatedAt: now,
    );
  }

  static const emptyDelta = '[{"insert":"\\n"}]';

  static Map<String, Object?> toRow(Note n) => {
        'id': n.id,
        'title': n.title,
        'body_delta': n.bodyDelta,
        'plain_text': n.plainText,
        'tags': jsonEncode(n.tags),
        'pinned': n.pinned ? 1 : 0,
        'created_at': n.createdAt.millisecondsSinceEpoch,
        'updated_at': n.updatedAt.millisecondsSinceEpoch,
      };

  static Note fromRow(Map<String, Object?> r, List<Attachment> attachments) {
    List<String> tags = const [];
    try {
      tags = (jsonDecode(r['tags'] as String? ?? '[]') as List)
          .map((e) => e.toString())
          .toList();
    } catch (_) {}
    return Note(
      id: r['id'] as String,
      title: r['title'] as String,
      bodyDelta: r['body_delta'] as String,
      plainText: r['plain_text'] as String,
      tags: tags,
      pinned: (r['pinned'] as int? ?? 0) == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
      attachments: attachments,
    );
  }

  static Map<String, Object?> attachmentToRow(Attachment a) => {
        'id': a.id,
        'note_id': a.noteId,
        'relative_path': a.relativePath,
        'width': a.width,
        'height': a.height,
        'created_at': a.createdAt.millisecondsSinceEpoch,
      };

  static Attachment attachmentFromRow(Map<String, Object?> r) => Attachment(
        id: r['id'] as String,
        noteId: r['note_id'] as String,
        relativePath: r['relative_path'] as String,
        width: r['width'] as int?,
        height: r['height'] as int?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
      );
}
