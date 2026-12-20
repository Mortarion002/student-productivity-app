import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/routes.dart';
import '../../core/data/expense_stats.dart';
import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/dates.dart';
import '../../core/util/money.dart';
import '../../ui/rows.dart';
import '../../ui/widgets.dart';
import '../planner/planner_logic.dart';

class HomeSummary {
  const HomeSummary({
    required this.dueToday,
    required this.doneToday,
    required this.overdue,
    required this.doneThisWeek,
    required this.upNext,
  });

  /// Open tasks due today.
  final int dueToday;

  /// Tasks due today that are done.
  final int doneToday;
  final int overdue;
  final int doneThisWeek;
  final List<Task> upNext;

  int get totalToday => dueToday + doneToday;

  static HomeSummary from(List<Task> tasks, DateTime now) {
    final today = dateOnly(now);
    final weekStart = startOfWeek(now);
    final dueTodayAll = tasks.where((t) => t.dueOn == today);
    final upNext = tasks.where((t) => !t.isDone && t.dueOn != null).toList()..sort(compareTasks);
    return HomeSummary(
      dueToday: dueTodayAll.where((t) => !t.isDone).length,
      doneToday: dueTodayAll.where((t) => t.isDone).length,
      overdue: tasks.where((t) => t.isOverdue(now)).length,
      doneThisWeek: tasks
          .where((t) => t.isDone && t.completedAt != null && !t.completedAt!.isBefore(weekStart))
          .length,
      upNext: upNext.take(3).toList(),
    );
  }
}

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final now = ref.watch(clockProvider)();
    final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
    final expenses = ref.watch(expensesProvider).value ?? const <Expense>[];
    final notes = ref.watch(notesProvider).value ?? const <Note>[];
    final s = HomeSummary.from(tasks, now);
    final repo = ref.read(taskRepositoryProvider);

    final thisMonth = monthTotal(expenses, now);
    final lastMonth = monthTotal(expenses, DateTime(now.year, now.month - 1));
    final recent = expenses.where((e) => !e.archived).take(3).toList();
    final bottom = Space.navClearance(MediaQuery.paddingOf(context).bottom);

    void openPlanner([TaskFilter filter = TaskFilter.all]) {
      ref.read(plannerFilterProvider.notifier).set(filter);
      context.go(Routes.planner);
    }

    String monthDelta() {
      if (lastMonth == 0) return DateFormat('MMMM').format(now);
      final d = thisMonth - lastMonth;
      return '${d <= 0 ? '↓' : '↑'} ${formatMoneyShort(d.abs())}';
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(Space.screen, 12, Space.screen, bottom),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(greeting(now), style: PlannerText.headline.copyWith(color: c.ink)),
                      ),
                      Text(DateFormat('EEEE, d MMMM').format(now),
                          style: PlannerText.caption.copyWith(color: c.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => context.push(Routes.settings),
                  style: IconButton.styleFrom(
                    backgroundColor: c.surface,
                    side: BorderSide(color: c.border),
                    minimumSize: const Size(48, 48),
                  ),
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _HeroCard(summary: s, onAdd: () => context.push(Routes.newTask), onOpen: () => openPlanner()),
            const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: StatTile(
                      icon: Icons.currency_rupee_rounded,
                      label: 'Spent',
                      value: formatMoneyShort(thisMonth),
                      sub: monthDelta(),
                      color: c.tileOrange,
                      onTap: () => context.push(Routes.insights),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      icon: Icons.check_rounded,
                      label: 'Done',
                      value: '${s.doneThisWeek}',
                      sub: 'this week',
                      color: c.tileGreen,
                      onTap: () => openPlanner(TaskFilter.done),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: StatTile(
                      icon: Icons.sticky_note_2_outlined,
                      label: 'Notes',
                      value: '${notes.length}',
                      sub: notes.isEmpty ? 'none yet' : 'saved',
                      color: c.tileBlue,
                      onTap: () => context.go(Routes.notes),
                    ),
                  ),
                ],
              ),
            ),
            if (s.overdue > 0) ...[
              const SizedBox(height: 10),
              AppCard(
                color: c.tileLemon,
                bordered: false,
                radius: Radii.tile,
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                onTap: () => openPlanner(TaskFilter.overdue),
                child: Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: c.ink),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${s.overdue} overdue ${s.overdue == 1 ? 'task' : 'tasks'}. Catch up?',
                          style: PlannerText.titleSmall.copyWith(color: c.ink)),
                    ),
                    Icon(Icons.chevron_right_rounded, color: c.ink),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            SectionHeader(title: 'Up next', actionLabel: 'See all', onAction: () => openPlanner(TaskFilter.upcoming)),
            if (s.upNext.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No dated tasks coming up.', style: PlannerText.body.copyWith(color: c.muted)),
              ),
            for (final t in s.upNext)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TaskRow(
                  task: t,
                  now: now,
                  onToggle: () => repo.setDone(t.id, !t.isDone),
                  onTap: () => context.push(Routes.task(t.id)),
                ),
              ),
            const SizedBox(height: 4),
            SectionHeader(title: 'Recent spending', actionLabel: 'See all', onAction: () => context.go(Routes.money)),
            if (recent.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No expenses logged yet.', style: PlannerText.body.copyWith(color: c.muted)),
              ),
            for (final e in recent)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ExpenseRow(expense: e, showDate: true, onTap: () => context.push(Routes.expense(e.id))),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.summary, required this.onAdd, required this.onOpen});
  final HomeSummary summary;
  final VoidCallback onAdd;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = summary;
    final empty = s.totalToday == 0;
    final headline = empty
        ? 'Nothing due today'
        : s.dueToday == 0
            ? 'All done'
            : '${s.dueToday} ${s.dueToday == 1 ? 'task' : 'tasks'} left';

    Widget pill(String label, VoidCallback onTap, {required bool primary}) => Expanded(
          child: Material(
            color: primary ? c.accent : Colors.white.withValues(alpha: 0.12),
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(label,
                      style: PlannerText.titleSmall.copyWith(
                          color: primary ? c.onAccent : c.onHero, fontSize: 15, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(Space.card),
      decoration: BoxDecoration(
        color: c.hero,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.heroBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  label: empty ? 'Today: nothing due' : 'Today: $headline, ${s.doneToday} of ${s.totalToday} done',
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Overline('Today', color: c.onHeroMuted),
                      const SizedBox(height: 6),
                      Text(headline,
                          style: (empty ? PlannerText.title.copyWith(fontSize: 26, height: 32 / 26) : PlannerText.displayNumber.copyWith(fontSize: 36, height: 42 / 36))
                              .copyWith(color: c.onHero)),
                      if (s.overdue > 0) ...[
                        const SizedBox(height: 4),
                        Text('${s.overdue} overdue', style: PlannerText.caption.copyWith(color: c.accent)),
                      ],
                    ],
                  ),
                ),
              ),
              if (!empty)
                ProgressRing(
                  value: s.totalToday == 0 ? 0 : s.doneToday / s.totalToday,
                  color: c.accent,
                  track: Colors.white.withValues(alpha: 0.12),
                  child: Text('${s.doneToday}/${s.totalToday}',
                      style: PlannerText.label.copyWith(color: c.onHero, fontFeatures: kTabular)),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: empty
                ? [pill('Plan something', onAdd, primary: true)]
                : [
                    pill('Add task', onAdd, primary: true),
                    const SizedBox(width: 10),
                    pill('Open planner', onOpen, primary: false),
                  ],
          ),
        ],
      ),
    );
  }
}
