import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../core/model/models.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import '../core/util/dates.dart';
import '../core/util/money.dart';
import 'widgets.dart';

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.now,
    required this.onToggle,
    required this.onTap,
  });

  final Task task;
  final DateTime now;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = task.isDone;
    final overdue = task.isOverdue(now);
    final due = task.dueOn == null ? null : relativeDay(task.dueOn!, now);
    final semantic = [
      task.title,
      if (done) 'done' else if (task.status == TaskStatus.inProgress) 'in progress',
      if (due != null) overdue ? 'overdue, was due $due' : 'due $due',
      if (task.course.isNotEmpty) task.course,
      if (task.priority == Priority.high) 'high priority',
    ].join(', ');

    return AppCard(
      radius: Radii.tile,
      padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
      onTap: onTap,
      child: Semantics(
        label: semantic,
        excludeSemantics: true,
        customSemanticsActions: {
          CustomSemanticsAction(label: done ? 'Mark not done' : 'Mark done'): onToggle,
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Row(
            children: [
              _CheckCircle(done: done, onTap: onToggle),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: PlannerText.titleSmall.copyWith(
                        color: done ? c.muted : c.ink,
                        decoration: done ? TextDecoration.lineThrough : null,
                        decorationColor: c.muted,
                      ),
                    ),
                    if (due != null || task.course.isNotEmpty || task.status == TaskStatus.inProgress) ...[
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (task.course.isNotEmpty)
                            _Chip(task.course, bg: c.tileGreen, fg: c.onPositiveContainer),
                          if (task.status == TaskStatus.inProgress)
                            _Chip('In progress', bg: c.tileBlue, fg: c.ink),
                          if (due != null)
                            Text(due,
                                style: PlannerText.caption.copyWith(
                                    color: overdue ? c.accentInk : c.muted,
                                    fontWeight: overdue ? FontWeight.w700 : FontWeight.w500)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (task.priority != Priority.low && !done)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: task.priority == Priority.high ? c.accent : c.ink.withValues(alpha: 0.4),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {required this.bg, required this.fg});
  final String text;
  final Color bg, fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: PlannerText.label.copyWith(color: fg)),
      );
}

class _CheckCircle extends StatelessWidget {
  const _CheckCircle({required this.done, required this.onTap});
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox.square(
      dimension: 48,
      child: InkResponse(
        radius: 24,
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Center(
          child: AnimatedScale(
            scale: done ? 1 : 0.92,
            duration: context.motion(Motion.fast),
            child: AnimatedContainer(
              duration: context.motion(Motion.fast),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? c.positive : Colors.transparent,
                border: Border.all(color: done ? c.positive : c.muted, width: 2),
              ),
              child: done ? const Icon(Icons.check_rounded, size: 18, color: Colors.white) : null,
            ),
          ),
        ),
      ),
    );
  }
}

class ExpenseRow extends StatelessWidget {
  const ExpenseRow({super.key, required this.expense, required this.onTap, this.showDate = false});

  final Expense expense;
  final VoidCallback onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meta = [
      expense.category.label,
      showDate ? DateFormat('d MMM').format(expense.spentOn) : DateFormat.jm().format(expense.spentAt),
      if (expense.archived) 'Archived',
    ].join(' · ');
    return AppCard(
      radius: Radii.tile,
      padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
      onTap: onTap,
      semanticLabel: '${expense.displayTitle}, ${formatMoney(expense.amountMinor)}, $meta',
      child: ExcludeSemantics(
        child: Builder(builder: (context) {
          // At large text sizes the amount moves under the title instead of
          // squeezing it off screen.
          final stacked = MediaQuery.textScalerOf(context).scale(10) > 15;
          final amount = Text(formatMoney(expense.amountMinor),
              style: PlannerText.bodyStrong.copyWith(
                  color: expense.archived ? c.muted : c.ink, fontWeight: FontWeight.w700));
          return Row(
            children: [
              CategoryGlyph(expense.category),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(expense.displayTitle,
                        maxLines: stacked ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: PlannerText.titleSmall.copyWith(color: c.ink)),
                    Text(meta, style: PlannerText.caption.copyWith(color: c.muted)),
                    if (stacked) amount,
                  ],
                ),
              ),
              if (!stacked) ...[const SizedBox(width: 8), amount],
            ],
          );
        }),
      ),
    );
  }
}

/// Background shown behind a row while it is swiped.
Widget swipeBackground(BuildContext context, {required bool start, required IconData icon, required String label, required Color bg, required Color fg}) {
  return Container(
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.tile)),
    padding: const EdgeInsets.symmetric(horizontal: 24),
    alignment: start ? Alignment.centerLeft : Alignment.centerRight,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: fg),
        const SizedBox(width: 8),
        Text(label, style: PlannerText.label.copyWith(color: fg, fontSize: 14)),
      ],
    ),
  );
}
