import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/model/models.dart';
import '../../core/util/dates.dart';

enum TaskFilter {
  all('All'),
  upcoming('Upcoming'),
  overdue('Overdue'),
  inProgress('In progress'),
  done('Done');

  const TaskFilter(this.label);
  final String label;
}

bool matchesFilter(Task t, TaskFilter f, DateTime now) => switch (f) {
      TaskFilter.all => true,
      TaskFilter.upcoming => !t.isDone && !t.isOverdue(now),
      TaskFilter.overdue => t.isOverdue(now),
      TaskFilter.inProgress => t.status == TaskStatus.inProgress,
      TaskFilter.done => t.isDone,
    };

enum GroupKind { overdue, today, tomorrow, thisWeek, later, noDate, done }

class TaskGroup {
  const TaskGroup(this.kind, this.tasks);
  final GroupKind kind;
  final List<Task> tasks;

  String get title => switch (kind) {
        GroupKind.overdue => 'Overdue',
        GroupKind.today => 'Today',
        GroupKind.tomorrow => 'Tomorrow',
        GroupKind.thisWeek => 'This week',
        GroupKind.later => 'Later',
        GroupKind.noDate => 'No date',
        GroupKind.done => 'Done',
      };
}

GroupKind groupOf(Task t, DateTime now) {
  if (t.isDone) return GroupKind.done;
  final due = t.dueOn;
  if (due == null) return GroupKind.noDate;
  final d = daysBetween(now, due);
  if (d < 0) return GroupKind.overdue;
  if (d == 0) return GroupKind.today;
  if (d == 1) return GroupKind.tomorrow;
  if (d < 7) return GroupKind.thisWeek;
  return GroupKind.later;
}

int compareTasks(Task a, Task b) {
  final ad = a.dueOn, bd = b.dueOn;
  if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
  if (ad == null && bd != null) return 1;
  if (ad != null && bd == null) return -1;
  final p = b.priority.index.compareTo(a.priority.index);
  if (p != 0) return p;
  return a.createdAt.compareTo(b.createdAt);
}

/// Filters, groups and sorts tasks for the Planner list. Done tasks go last,
/// most recently completed first.
List<TaskGroup> groupTasks(List<Task> tasks, TaskFilter filter, DateTime now) {
  final byKind = <GroupKind, List<Task>>{};
  for (final t in tasks) {
    if (!matchesFilter(t, filter, now)) continue;
    byKind.putIfAbsent(groupOf(t, now), () => []).add(t);
  }
  return [
    for (final k in GroupKind.values)
      if (byKind[k] != null)
        TaskGroup(
          k,
          byKind[k]!
            ..sort(k == GroupKind.done
                ? (a, b) => (b.completedAt ?? b.updatedAt).compareTo(a.completedAt ?? a.updatedAt)
                : compareTasks),
        ),
  ];
}

Map<TaskFilter, int> filterCounts(List<Task> tasks, DateTime now) => {
      for (final f in TaskFilter.values)
        f: tasks.where((t) => matchesFilter(t, f, now)).length,
    };

/// Distinct non-empty course names, most used first.
List<String> courseSuggestions(List<Task> tasks) {
  final counts = <String, int>{};
  for (final t in tasks) {
    final c = t.course.trim();
    if (c.isNotEmpty) counts[c] = (counts[c] ?? 0) + 1;
  }
  final list = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  return list;
}

class PlannerFilter extends Notifier<TaskFilter> {
  @override
  TaskFilter build() => TaskFilter.all;
  void set(TaskFilter f) => state = f;
}

final plannerFilterProvider = NotifierProvider<PlannerFilter, TaskFilter>(PlannerFilter.new);
