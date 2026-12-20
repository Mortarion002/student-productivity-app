import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_quill_delta_from_html/flutter_quill_delta_from_html.dart';

import '../model/models.dart';
import '../util/dates.dart';
import '../util/ids.dart';
import '../util/money.dart';

/// Result of parsing one legacy collection: good records plus a count of skipped ones.
class Parsed<T> {
  Parsed(this.items, this.skipped);
  final List<T> items;
  final int skipped;
}

/// The placeholder the old rich editor wrote next to images.
const legacyImagePlaceholder = '[Image attached - will display in note view]';

/// Accepts a zustand `{"state": {"<field>": [...]}, "version": n}` wrapper,
/// a `{"<field>": [...]}` object, or a bare array.
List<dynamic> unwrapList(Object? decoded, String field) {
  if (decoded is List) return decoded;
  if (decoded is Map) {
    final state = decoded['state'];
    if (state is Map && state[field] is List) return state[field] as List;
    if (decoded[field] is List) return decoded[field] as List;
  }
  return const [];
}

Object? tryDecode(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  try {
    return jsonDecode(raw);
  } catch (_) {
    return null;
  }
}

DateTime? _instant(Object? v) {
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v)?.toLocal();
  if (v is num) return DateTime.fromMillisecondsSinceEpoch(v.toInt());
  return null;
}

String _str(Object? v) => v is String ? v : (v == null ? '' : v.toString());

/// Old expense records: `{id, amount (rupees), category, note?, date (ISO), createdAt, updatedAt?}`.
Parsed<Expense> parseLegacyExpenses(List<dynamic> list, {required DateTime now}) {
  final out = <Expense>[];
  var skipped = 0;
  for (final r in list) {
    try {
      if (r is! Map) throw const FormatException('not an object');
      final amount = r['amount'];
      final num? rupees = amount is num ? amount : num.tryParse(_str(amount));
      if (rupees == null || rupees < 0) throw const FormatException('amount');
      final spentAt = _instant(r['date']) ?? _instant(r['createdAt']) ?? now;
      final created = _instant(r['createdAt']) ?? spentAt;
      out.add(Expense(
        id: _str(r['id']).isEmpty ? newId() : _str(r['id']),
        amountMinor: rupeesToMinor(rupees),
        category: ExpenseCategory.parse(_str(r['category'])),
        note: _str(r['note']).trim(),
        spentAt: spentAt,
        spentOn: dateOnly(spentAt),
        createdAt: created,
        updatedAt: _instant(r['updatedAt']) ?? created,
      ));
    } catch (_) {
      skipped++;
    }
  }
  return Parsed(out, skipped);
}

/// Merges expense lists, de-duplicating by id; the newer `updatedAt` wins.
List<Expense> mergeExpenses(Iterable<Expense> a, Iterable<Expense> b) {
  final byId = <String, Expense>{};
  for (final e in [...a, ...b]) {
    final prev = byId[e.id];
    if (prev == null || e.updatedAt.isAfter(prev.updatedAt)) byId[e.id] = e;
  }
  return byId.values.toList();
}

Priority _priority(Object? v) => switch (_str(v).toLowerCase()) {
      'low' => Priority.low,
      'high' => Priority.high,
      _ => Priority.medium,
    };

TaskStatus _status(Object? v) => switch (_str(v).toLowerCase()) {
      'done' || 'completed' => TaskStatus.done,
      'in-progress' || 'in_progress' || 'inprogress' => TaskStatus.inProgress,
      _ => TaskStatus.todo,
    };

/// Old task records: `{id, title, description?, dueDate?, course?, priority, status, createdAt, updatedAt?}`.
Parsed<Task> parseLegacyTasks(List<dynamic> list, {required DateTime now}) {
  final out = <Task>[];
  var skipped = 0;
  for (final r in list) {
    try {
      if (r is! Map) throw const FormatException('not an object');
      final title = _str(r['title']).trim();
      if (title.isEmpty) throw const FormatException('title');
      final created = _instant(r['createdAt']) ?? now;
      final updated = _instant(r['updatedAt']) ?? created;
      final due = _instant(r['dueDate']);
      final status = _status(r['status']);
      out.add(Task(
        id: _str(r['id']).isEmpty ? newId() : _str(r['id']),
        title: title,
        description: _str(r['description']).trim(),
        dueOn: due == null ? null : dateOnly(due),
        course: _str(r['course']).trim(),
        priority: _priority(r['priority']),
        status: status,
        createdAt: created,
        updatedAt: updated,
        completedAt: status == TaskStatus.done ? updated : null,
      ));
    } catch (_) {
      skipped++;
    }
  }
  return Parsed(out, skipped);
}

/// A legacy note before its images are moved: [imageUris] are the original file URIs.
class LegacyNote {
  LegacyNote(this.note, this.html, this.imageUris);
  final Note note;
  final String html;
  final List<String> imageUris;
}

Parsed<LegacyNote> parseLegacyNotes(List<dynamic> list, {required DateTime now}) {
  final out = <LegacyNote>[];
  var skipped = 0;
  for (final r in list) {
    try {
      if (r is! Map) throw const FormatException('not an object');
      final created = _instant(r['createdAt']) ?? now;
      final atts = r['attachments'] is List ? r['attachments'] as List : const [];
      final uris = <String>[
        for (final a in atts)
          if (a is Map && _str(a['uri']).isNotEmpty) _str(a['uri']),
      ];
      final tags = r['tags'] is List ? [for (final t in r['tags'] as List) _str(t)] : <String>[];
      out.add(LegacyNote(
        Note(
          id: _str(r['id']).isEmpty ? newId() : _str(r['id']),
          title: _str(r['title']).trim(),
          bodyDelta: '',
          plainText: '',
          tags: tags.where((t) => t.trim().isNotEmpty).toList(),
          pinned: r['pinned'] == true,
          createdAt: created,
          updatedAt: _instant(r['updatedAt']) ?? created,
        ),
        _str(r['body']),
        uris,
      ));
    } catch (_) {
      skipped++;
    }
  }
  return Parsed(out, skipped);
}

/// Converts old note HTML to Quill Delta JSON. Image sources are rewritten
/// with [mapImage]; images it maps to null are dropped. Placeholder text is removed.
String legacyHtmlToDelta(String html, String? Function(String src) mapImage) {
  var h = html.replaceAll(legacyImagePlaceholder, '');
  h = h.replaceAllMapped(RegExp(r'''<img[^>]*?src\s*=\s*["']([^"']+)["'][^>]*>''', caseSensitive: false), (m) {
    final mapped = mapImage(m.group(1)!);
    return mapped == null ? '' : '<p><img src="$mapped"></p>';
  });
  final looksLikeHtml = RegExp(r'<[a-zA-Z][^>]*>').hasMatch(h);
  if (!looksLikeHtml) {
    final text = h.trim();
    return jsonEncode([
      {'insert': '${text.isEmpty ? '' : text}\n'},
    ]);
  }
  try {
    final delta = HtmlToDelta().convert(h);
    final ops = delta.toJson();
    if (ops.isEmpty) return jsonEncode([{'insert': '\n'}]);
    final last = ops.last['insert'];
    if (last is! String || !last.endsWith('\n')) ops.add({'insert': '\n'});
    return jsonEncode(ops);
  } catch (_) {
    final text = h.replaceAll(RegExp(r'<[^>]+>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    return jsonEncode([{'insert': '$text\n'}]);
  }
}

/// Plain text from Delta JSON (string inserts only).
String deltaPlainText(String deltaJson) {
  try {
    final ops = jsonDecode(deltaJson) as List;
    final b = StringBuffer();
    for (final op in ops) {
      if (op is Map && op['insert'] is String) b.write(op['insert']);
    }
    return b.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  } catch (_) {
    return '';
  }
}

/// `student_theme_v1` stores `{state:{dark:bool}}`; `app-settings-theme-v2` stores
/// `light|dark|system`. The newer key wins.
ThemeMode? parseLegacyTheme({String? v1, String? v2}) {
  final m = (v2 ?? '').replaceAll('"', '').trim().toLowerCase();
  if (m == 'light') return ThemeMode.light;
  if (m == 'dark') return ThemeMode.dark;
  if (m == 'system') return ThemeMode.system;
  final d = tryDecode(v1);
  if (d is Map) {
    final s = d['state'] is Map ? d['state'] as Map : d;
    if (s['dark'] == true) return ThemeMode.dark;
    if (s['dark'] == false) return ThemeMode.light;
  }
  return null;
}
