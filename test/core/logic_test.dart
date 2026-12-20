import 'package:flutter_test/flutter_test.dart';
import 'package:student_planner/core/data/expense_stats.dart';
import 'package:student_planner/core/model/models.dart';
import 'package:student_planner/features/home/home_screen.dart';
import 'package:student_planner/features/notes/notes_screen.dart';
import 'package:student_planner/features/planner/planner_logic.dart';

final now = DateTime(2026, 12, 20, 18); // Sunday evening

Task task(String id,
        {DateTime? due,
        TaskStatus status = TaskStatus.todo,
        Priority priority = Priority.medium,
        String course = '',
        DateTime? completedAt}) =>
    Task(
      id: id,
      title: id,
      dueOn: due,
      status: status,
      priority: priority,
      course: course,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      completedAt: completedAt,
    );

Expense expense(int rupees, DateTime day,
        {ExpenseCategory cat = ExpenseCategory.food, bool archived = false}) =>
    Expense(
      id: '${day.toIso8601String()}-$rupees-${cat.key}',
      amountMinor: rupees * 100,
      category: cat,
      spentAt: day.add(const Duration(hours: 12)),
      spentOn: day,
      archived: archived,
      createdAt: day,
      updatedAt: day,
    );

void main() {
  group('planner', () {
    final tasks = [
      task('overdue', due: DateTime(2026, 12, 18)),
      task('today-high', due: DateTime(2026, 12, 20), priority: Priority.high),
      task('today-low', due: DateTime(2026, 12, 20), priority: Priority.low),
      task('tomorrow', due: DateTime(2026, 12, 21), status: TaskStatus.inProgress),
      task('week', due: DateTime(2026, 12, 25)),
      task('later', due: DateTime(2027, 1, 30)),
      task('nodate'),
      task('done-old', status: TaskStatus.done, completedAt: DateTime(2026, 12, 10)),
      task('done-new', status: TaskStatus.done, completedAt: DateTime(2026, 12, 19)),
    ];

    test('groups in order with sorting inside groups', () {
      final g = groupTasks(tasks, TaskFilter.all, now);
      expect(g.map((x) => x.kind), [
        GroupKind.overdue,
        GroupKind.today,
        GroupKind.tomorrow,
        GroupKind.thisWeek,
        GroupKind.later,
        GroupKind.noDate,
        GroupKind.done,
      ]);
      expect(g[1].tasks.map((t) => t.id), ['today-high', 'today-low']);
      expect(g.last.tasks.map((t) => t.id), ['done-new', 'done-old']);
    });

    test('filters and counts', () {
      final counts = filterCounts(tasks, now);
      expect(counts[TaskFilter.all], 9);
      expect(counts[TaskFilter.overdue], 1);
      expect(counts[TaskFilter.done], 2);
      expect(counts[TaskFilter.inProgress], 1);
      expect(counts[TaskFilter.upcoming], 6);
      final g = groupTasks(tasks, TaskFilter.overdue, now);
      expect(g.single.tasks.single.id, 'overdue');
    });

    test('course suggestions by frequency', () {
      final s = courseSuggestions([
        task('a', course: 'BIO'),
        task('b', course: 'MATH'),
        task('c', course: 'MATH'),
        task('d', course: ' '),
      ]);
      expect(s, ['MATH', 'BIO']);
    });

    test('home summary', () {
      final s = HomeSummary.from([
        ...tasks,
        task('today-done', due: DateTime(2026, 12, 20), status: TaskStatus.done, completedAt: DateTime(2026, 12, 20, 9)),
      ], now);
      expect(s.dueToday, 2);
      expect(s.doneToday, 1);
      expect(s.overdue, 1);
      // Week starts Monday 14 Dec: done-new (19th) and today-done count, done-old (10th) doesn't.
      expect(s.doneThisWeek, 2);
      expect(s.upNext.map((t) => t.id), ['overdue', 'today-high', 'today-low']);
    });
  });

  group('expense stats', () {
    final es = [
      expense(100, DateTime(2026, 12, 20)),
      expense(50, DateTime(2026, 12, 20), cat: ExpenseCategory.transport),
      expense(300, DateTime(2026, 12, 1), cat: ExpenseCategory.books),
      expense(999, DateTime(2026, 12, 5), archived: true),
      expense(200, DateTime(2026, 11, 30)),
      expense(80, DateTime(2025, 6, 1)),
    ];

    test('month totals use local days and skip archived', () {
      expect(monthTotal(es, now), 45000);
      expect(monthTotal(es, DateTime(2026, 11)), 20000);
      expect(monthTotal(es, now, includeArchived: true), 144900);
    });

    test('category totals sorted with shares', () {
      final c = categoryTotals(es.where((e) => !e.archived && e.spentOn.month == 12 && e.spentOn.year == 2026));
      expect(c.map((x) => x.category), [ExpenseCategory.books, ExpenseCategory.food, ExpenseCategory.transport]);
      expect(c.first.share, closeTo(300 / 450, 1e-9));
    });

    test('group by day, newest first', () {
      final g = groupByDay(es.where((e) => !e.archived));
      expect(g.first.day, DateTime(2026, 12, 20));
      expect(g.first.total, 15000);
    });

    test('insights: 7 days', () {
      final d = computeInsights(es, range: InsightRange.week, month: now, now: now);
      expect(d.total, 15000);
      expect(d.count, 2);
      expect(d.series, hasLength(7));
      expect(d.series.last, 15000);
      expect(d.dailyAverage, (15000 / 7).round());
      expect(d.average, 7500);
    });

    test('insights: month uses days elapsed for the current month', () {
      final d = computeInsights(es, range: InsightRange.month, month: DateTime(2026, 12), now: now);
      expect(d.total, 45000);
      expect(d.series, hasLength(31));
      expect(d.dailyAverage, (45000 / 20).round());
      final nov = computeInsights(es, range: InsightRange.month, month: DateTime(2026, 11), now: now);
      expect(nov.total, 20000);
      expect(nov.dailyAverage, (20000 / 30).round());
    });

    test('insights: all time, with and without archived', () {
      final d = computeInsights(es, range: InsightRange.all, month: now, now: now);
      expect(d.total, 73000);
      expect(d.series, hasLength(30));
      final withArchived = computeInsights(es, range: InsightRange.all, month: now, now: now, includeArchived: true);
      expect(withArchived.total, 172900);
    });

    test('insights: empty data', () {
      final d = computeInsights(const [], range: InsightRange.all, month: now, now: now);
      expect(d.total, 0);
      expect(d.peakIndex, -1);
      expect(d.categories, isEmpty);
    });
  });

  test('note search matches title, body and tags', () {
    final n = Note(
      id: '1',
      title: 'Organic chemistry',
      bodyDelta: '',
      plainText: 'Benzene rings',
      tags: const ['exam'],
      createdAt: now,
      updatedAt: now,
    );
    expect(noteMatches(n, ''), isTrue);
    expect(noteMatches(n, 'CHEM'), isTrue);
    expect(noteMatches(n, 'benzene'), isTrue);
    expect(noteMatches(n, 'exa'), isTrue);
    expect(noteMatches(n, 'physics'), isFalse);
  });
}
