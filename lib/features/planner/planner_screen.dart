import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../ui/rows.dart';
import '../../ui/widgets.dart';
import 'planner_logic.dart';

class PlannerScreen extends ConsumerWidget {
  const PlannerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final tasks = ref.watch(tasksProvider).value ?? const <Task>[];
    final filter = ref.watch(plannerFilterProvider);
    final now = ref.watch(clockProvider)();
    final groups = groupTasks(tasks, filter, now);
    final counts = filterCounts(tasks, now);
    final open = tasks.where((t) => !t.isDone).length;
    final bottom = Space.navClearance(MediaQuery.paddingOf(context).bottom);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: TabHeader(
                title: 'Planner',
                subtitle: tasks.isEmpty ? null : '$open open · ${tasks.length - open} done',
              ),
            ),
            if (tasks.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.screen, 4, Space.screen, 12),
                sliver: SliverToBoxAdapter(
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, (f, label, color, icon)) in [
                          (TaskFilter.upcoming, 'Upcoming', c.tileBlue, Icons.event_rounded),
                          (TaskFilter.overdue, 'Overdue', c.tileOrange, Icons.bolt_rounded),
                          (TaskFilter.done, 'Done', c.tileGreen, Icons.check_rounded),
                        ].indexed) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: StatTile(
                              icon: icon,
                              label: label,
                              value: '${counts[f] ?? 0}',
                              color: color,
                              onTap: () => ref.read(plannerFilterProvider.notifier).set(f),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: FilterChipRow<TaskFilter>(
                options: TaskFilter.values,
                selected: filter,
                label: (f) => f.label,
                count: (f) => counts[f] ?? 0,
                onSelected: ref.read(plannerFilterProvider.notifier).set,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            if (groups.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.all(Space.screen),
                sliver: SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.check_box_outlined,
                    tile: c.tileGreen,
                    message: _emptyMessage(filter, tasks.isEmpty),
                    action: tasks.isEmpty ? 'Add a task' : null,
                    onAction: () => context.push(Routes.newTask),
                  ),
                ),
              ),
            for (final g in groups) ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.screen, 8, Space.screen, 0),
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(
                    title: '${g.title}  ·  ${g.tasks.length}',
                    color: g.kind == GroupKind.overdue ? c.accentInk : null,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screen),
                sliver: SliverList.separated(
                  itemCount: g.tasks.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => SwipeableTaskRow(task: g.tasks[i], now: now),
                ),
              ),
            ],
            SliverToBoxAdapter(child: SizedBox(height: bottom)),
          ],
        ),
      ),
    );
  }

  static String _emptyMessage(TaskFilter f, bool noTasks) {
    if (noTasks) return 'No tasks yet. Add assignments, readings and exams here.';
    return switch (f) {
      TaskFilter.all => 'No tasks.',
      TaskFilter.upcoming => 'Nothing coming up. Enjoy the calm.',
      TaskFilter.overdue => 'Nothing overdue. Nice work.',
      TaskFilter.inProgress => 'Nothing in progress right now.',
      TaskFilter.done => 'Nothing finished yet.',
    };
  }
}

/// Task row with swipe right to toggle done and swipe left to delete (with undo).
class SwipeableTaskRow extends ConsumerWidget {
  const SwipeableTaskRow({super.key, required this.task, required this.now});

  final Task task;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final repo = ref.read(taskRepositoryProvider);

    Future<void> delete() async {
      await repo.delete(task.id);
      if (!context.mounted) return;
      showAppSnackBar(context, 'Task deleted',
          actionLabel: 'Undo', onAction: () => repo.upsert(task));
    }

    return Semantics(
      customSemanticsActions: {CustomSemanticsAction(label: 'Delete'): delete},
      child: Dismissible(
        key: ValueKey('task-${task.id}'),
        background: swipeBackground(context,
            start: true,
            icon: task.isDone ? Icons.undo_rounded : Icons.check_rounded,
            label: task.isDone ? 'Not done' : 'Done',
            bg: c.positiveContainer,
            fg: c.onPositiveContainer),
        secondaryBackground: swipeBackground(context,
            start: false, icon: Icons.delete_outline_rounded, label: 'Delete', bg: c.dangerContainer, fg: c.danger),
        confirmDismiss: (dir) async {
          if (dir == DismissDirection.startToEnd) {
            HapticFeedback.mediumImpact();
            await repo.setDone(task.id, !task.isDone);
            return false;
          }
          HapticFeedback.mediumImpact();
          return true;
        },
        onDismissed: (_) => delete(),
        child: TaskRow(
          task: task,
          now: now,
          onToggle: () => repo.setDone(task.id, !task.isDone),
          onTap: () => context.push(Routes.task(task.id)),
        ),
      ),
    );
  }
}
