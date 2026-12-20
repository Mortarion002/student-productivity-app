import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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

class MoneyCategoryFilter extends Notifier<ExpenseCategory?> {
  @override
  ExpenseCategory? build() => null;
  void set(ExpenseCategory? c) => state = c;
}

final moneyCategoryProvider =
    NotifierProvider<MoneyCategoryFilter, ExpenseCategory?>(MoneyCategoryFilter.new);

class ShowArchived extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
}

final showArchivedProvider = NotifierProvider<ShowArchived, bool>(ShowArchived.new);

class MoneyScreen extends ConsumerWidget {
  const MoneyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final all = ref.watch(expensesProvider).value ?? const <Expense>[];
    final now = ref.watch(clockProvider)();
    final category = ref.watch(moneyCategoryProvider);
    final showArchived = ref.watch(showArchivedProvider);

    final visible = all
        .where((e) => showArchived || !e.archived)
        .where((e) => category == null || e.category == category)
        .toList();
    final groups = groupByDay(visible);
    final bottom = Space.navClearance(MediaQuery.paddingOf(context).bottom);
    final archivedCount = all.where((e) => e.archived).length;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: TabHeader(
                title: 'Money',
                subtitle: 'Expenses',
                trailing: PopupMenuButton<String>(
                  tooltip: 'More',
                  icon: const Icon(Icons.more_vert_rounded),
                  onSelected: (v) {
                    if (v == 'archived') ref.read(showArchivedProvider.notifier).toggle();
                    if (v == 'insights') context.push(Routes.insights);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'archived',
                      child: Text(showArchived ? 'Hide archived' : 'Show archived ($archivedCount)'),
                    ),
                    const PopupMenuItem(value: 'insights', child: Text('Insights')),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(Space.screen, 4, Space.screen, 12),
              sliver: SliverToBoxAdapter(child: _MonthSummary(all: all, now: now)),
            ),
            SliverToBoxAdapter(
              child: FilterChipRow<ExpenseCategory?>(
                options: const [null, ...ExpenseCategory.values],
                selected: category,
                label: (cat) => cat?.label ?? 'All',
                leading: (cat, sel) => cat == null
                    ? null
                    : Icon(categoryIcon(cat), size: 18, color: sel ? c.bg : c.ink),
                onSelected: ref.read(moneyCategoryProvider.notifier).set,
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            if (groups.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.all(Space.screen),
                sliver: SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.currency_rupee_rounded,
                    tile: c.tileOrange,
                    message: all.isEmpty
                        ? 'No expenses yet. Log what you spend to see where it goes.'
                        : 'Nothing here for this filter.',
                    action: all.isEmpty ? 'Add an expense' : null,
                    onAction: () => context.push(Routes.newExpense),
                  ),
                ),
              ),
            for (final g in groups) ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(Space.screen, 12, Space.screen, 6),
                sliver: SliverToBoxAdapter(
                  child: Semantics(
                    header: true,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(dayHeader(g.day, now),
                              style: PlannerText.titleSmall.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
                        ),
                        Text(formatMoney(g.total),
                            style: PlannerText.bodyStrong.copyWith(color: c.muted)),
                      ],
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: Space.screen),
                sliver: SliverList.separated(
                  itemCount: g.items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) => SwipeableExpenseRow(expense: g.items[i]),
                ),
              ),
            ],
            SliverToBoxAdapter(child: SizedBox(height: bottom)),
          ],
        ),
      ),
    );
  }
}

class _MonthSummary extends StatelessWidget {
  const _MonthSummary({required this.all, required this.now});
  final List<Expense> all;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final thisMonth = monthTotal(all, now);
    final lastMonth = monthTotal(all, DateTime(now.year, now.month - 1));
    final cats = categoryTotals(
        inDayRange(all, startOfMonth(now), startOfNextMonth(now))).take(3).toList();
    final diff = thisMonth - lastMonth;
    final lower = diff <= 0;
    final showDelta = lastMonth > 0;

    return AppCard(
      color: c.tileOrange,
      bordered: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Overline('This month', color: c.ink.withValues(alpha: 0.7)),
          const SizedBox(height: 6),
          Semantics(
            label: 'Spent this month: ${formatMoney(thisMonth)}',
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(formatMoneyShort(thisMonth), style: PlannerText.displayNumber.copyWith(color: c.ink)),
            ),
          ),
          if (showDelta) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: lower ? c.positiveContainer : c.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${lower ? '↓' : '↑'} ${formatMoneyShort(diff.abs())} vs last month',
                style: PlannerText.label.copyWith(color: lower ? c.onPositiveContainer : c.accentInk, fontSize: 13),
              ),
            ),
          ],
          if (cats.isNotEmpty) ...[
            const SizedBox(height: 16),
            for (final ct in cats)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  label: '${ct.category.label}: ${formatMoney(ct.minor)}, ${(ct.share * 100).round()} percent',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      Flexible(
                        flex: 3,
                        fit: FlexFit.tight,
                        child: Text(ct.category.label,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: PlannerText.caption.copyWith(color: c.ink)),
                      ),
                      Expanded(
                        flex: 4,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: ct.share,
                            minHeight: 8,
                            backgroundColor: c.surface.withValues(alpha: 0.6),
                            color: categoryColor(c, ct.category),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        flex: 3,
                        child: Text(formatMoneyShort(ct.minor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: PlannerText.caption.copyWith(color: c.ink, fontWeight: FontWeight.w700, fontFeatures: kTabular)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => context.push(Routes.insights),
              icon: const Icon(Icons.insights_rounded, size: 18),
              label: const Text('Insights'),
              style: OutlinedButton.styleFrom(
                foregroundColor: c.ink,
                backgroundColor: c.surface,
                side: const BorderSide(color: Color(0xFF141414), width: 1.5),
                minimumSize: const Size(48, 44),
                // Fixed padding: M3 scales button padding with text size,
                // which overflows the card at large text on small phones.
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: const StadiumBorder(),
                textStyle: PlannerText.label.copyWith(fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SwipeableExpenseRow extends ConsumerWidget {
  const SwipeableExpenseRow({super.key, required this.expense});
  final Expense expense;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final repo = ref.read(expenseRepositoryProvider);

    Future<void> delete() async {
      await repo.delete(expense.id);
      if (!context.mounted) return;
      showAppSnackBar(context, 'Expense deleted', actionLabel: 'Undo', onAction: () => repo.upsert(expense));
    }

    Future<void> toggleArchive() async {
      final archive = !expense.archived;
      await repo.setArchived(expense.id, archive);
      if (!context.mounted) return;
      showAppSnackBar(context, archive ? 'Expense archived' : 'Expense restored',
          actionLabel: 'Undo', onAction: () => repo.setArchived(expense.id, !archive));
    }

    return Semantics(
      customSemanticsActions: {
        CustomSemanticsAction(label: expense.archived ? 'Unarchive' : 'Archive'): toggleArchive,
        CustomSemanticsAction(label: 'Delete'): delete,
      },
      child: Dismissible(
        key: ValueKey('expense-${expense.id}'),
        background: swipeBackground(context,
            start: true,
            icon: expense.archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            label: expense.archived ? 'Unarchive' : 'Archive',
            bg: c.tileBlue,
            fg: c.ink),
        secondaryBackground: swipeBackground(context,
            start: false, icon: Icons.delete_outline_rounded, label: 'Delete', bg: c.dangerContainer, fg: c.danger),
        confirmDismiss: (dir) async {
          HapticFeedback.mediumImpact();
          if (dir == DismissDirection.startToEnd) {
            await toggleArchive();
            return false;
          }
          return true;
        },
        onDismissed: (_) => delete(),
        child: ExpenseRow(
          expense: expense,
          onTap: () => context.push(Routes.expense(expense.id)),
        ),
      ),
    );
  }
}
