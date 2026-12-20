import 'package:flutter/foundation.dart';

import '../util/dates.dart';

enum Priority { low, medium, high }

enum TaskStatus { todo, inProgress, done }

enum ExpenseCategory {
  food('food', 'Food'),
  transport('transport', 'Transport'),
  college('college', 'College'),
  books('books', 'Books'),
  snacks('snacks', 'Snacks'),
  other('other', 'Other');

  const ExpenseCategory(this.key, this.label);
  final String key;
  final String label;

  /// Accepts stored keys and the old app's display names ("Food"); unknown → other.
  static ExpenseCategory parse(String? raw) {
    final v = (raw ?? '').trim().toLowerCase();
    for (final c in values) {
      if (c.key == v) return c;
    }
    return other;
  }
}

@immutable
class Task {
  const Task({
    required this.id,
    required this.title,
    this.description = '',
    this.dueOn,
    this.course = '',
    this.priority = Priority.medium,
    this.status = TaskStatus.todo,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
  });

  final String id;
  final String title;
  final String description;

  /// Local calendar day, time part is always midnight.
  final DateTime? dueOn;
  final String course;
  final Priority priority;
  final TaskStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? completedAt;

  bool get isDone => status == TaskStatus.done;

  bool isOverdue(DateTime today) =>
      !isDone && dueOn != null && dueOn!.isBefore(dateOnly(today));

  Task copyWith({
    String? title,
    String? description,
    DateTime? Function()? dueOn,
    String? course,
    Priority? priority,
    TaskStatus? status,
    DateTime? updatedAt,
    DateTime? Function()? completedAt,
  }) =>
      Task(
        id: id,
        title: title ?? this.title,
        description: description ?? this.description,
        dueOn: dueOn != null ? dueOn() : this.dueOn,
        course: course ?? this.course,
        priority: priority ?? this.priority,
        status: status ?? this.status,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        completedAt: completedAt != null ? completedAt() : this.completedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is Task &&
      other.id == id &&
      other.title == title &&
      other.description == description &&
      other.dueOn == dueOn &&
      other.course == course &&
      other.priority == priority &&
      other.status == status &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, title, status, updatedAt);
}

@immutable
class Expense {
  const Expense({
    required this.id,
    required this.amountMinor,
    required this.category,
    this.note = '',
    required this.spentAt,
    required this.spentOn,
    this.archived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;

  /// Amount in paise.
  final int amountMinor;
  final ExpenseCategory category;
  final String note;
  final DateTime spentAt;

  /// Local calendar day the money was spent.
  final DateTime spentOn;
  final bool archived;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayTitle => note.trim().isEmpty ? category.label : note.trim();

  Expense copyWith({
    int? amountMinor,
    ExpenseCategory? category,
    String? note,
    DateTime? spentAt,
    DateTime? spentOn,
    bool? archived,
    DateTime? updatedAt,
  }) =>
      Expense(
        id: id,
        amountMinor: amountMinor ?? this.amountMinor,
        category: category ?? this.category,
        note: note ?? this.note,
        spentAt: spentAt ?? this.spentAt,
        spentOn: spentOn ?? this.spentOn,
        archived: archived ?? this.archived,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  @override
  bool operator ==(Object other) =>
      other is Expense &&
      other.id == id &&
      other.amountMinor == amountMinor &&
      other.category == category &&
      other.note == note &&
      other.spentOn == spentOn &&
      other.archived == archived &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, amountMinor, updatedAt);
}

@immutable
class Attachment {
  const Attachment({
    required this.id,
    required this.noteId,
    required this.relativePath,
    this.width,
    this.height,
    required this.createdAt,
  });

  final String id;
  final String noteId;

  /// Path under the app's attachments directory, e.g. `attachments/abc.jpg`.
  final String relativePath;
  final int? width;
  final int? height;
  final DateTime createdAt;
}

@immutable
class Note {
  const Note({
    required this.id,
    required this.title,
    required this.bodyDelta,
    required this.plainText,
    this.tags = const [],
    this.pinned = false,
    required this.createdAt,
    required this.updatedAt,
    this.attachments = const [],
  });

  final String id;
  final String title;

  /// Quill Delta JSON.
  final String bodyDelta;

  /// Plain-text projection of the body, for previews and search.
  final String plainText;
  final List<String> tags;
  final bool pinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<Attachment> attachments;

  String get displayTitle => title.trim().isEmpty ? 'Untitled note' : title.trim();

  Note copyWith({
    String? title,
    String? bodyDelta,
    String? plainText,
    List<String>? tags,
    bool? pinned,
    DateTime? updatedAt,
    List<Attachment>? attachments,
  }) =>
      Note(
        id: id,
        title: title ?? this.title,
        bodyDelta: bodyDelta ?? this.bodyDelta,
        plainText: plainText ?? this.plainText,
        tags: tags ?? this.tags,
        pinned: pinned ?? this.pinned,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        attachments: attachments ?? this.attachments,
      );
}
