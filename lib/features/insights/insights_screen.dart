import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/data/expense_stats.dart';
import '../../core/model/models.dart';
import '../../core/providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/util/dates.dart';
import '../../core/util/money.dart';
import '../../ui/widgets.dart';

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  InsightRange _range = InsightRange.days30;
  late DateTime _month = startOfMonth(ref.read(clockProvider)());
  bool _includeArchived = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final now = ref.watch(clockProvider)();
    final expenses = ref.watch(expensesProvider).value ?? const <Expense>[];
    final d = computeInsights(expenses,
        range: _range, month: _month, now: now, includeArchived: _includeArchived);
    final isCurrentMonth = _month == startOfMonth(now);

    return Scaffold(
      appBar: pushedAppBar(context, 'Insights'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 32),
        children: [
          SegmentedControl<InsightRange>(
            semanticLabel: 'Range',
            options: InsightRange.values,
            selected: _range,
            label: (r) => r.label,
            onChanged: (r) => setState(() => _range = r),
          ),
          if (_range == InsightRange.month) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                ),
                SizedBox(
                  width: 140,
                  child: Text(DateFormat('MMMM y').format(_month),
                      textAlign: TextAlign.center, style: PlannerText.titleSmall.copyWith(color: c.ink)),
                ),
                IconButton(
                  tooltip: 'Next month',
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: isCurrentMonth ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: StatTile(label: 'Total spent', value: formatMoneyShort(d.total), color: c.tileOrange)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Avg per expense', value: formatMoneyShort(d.average), color: c.tileBlue)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: StatTile(label: 'Transactions', value: '${d.count}', color: c.tileGreen)),
                const SizedBox(width: 10),
                Expanded(child: StatTile(label: 'Daily average', value: formatMoneyShort(d.dailyAverage), color: c.tileLilac)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Spending', style: PlannerText.titleSmall.copyWith(color: c.ink, fontWeight: FontWeight.w700))),
                    Text(_range == InsightRange.month ? DateFormat('MMM y').format(_month) : 'Last ${d.series.length} days',
                        style: PlannerText.caption.copyWith(color: c.muted)),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(height: 180, child: _SpendChart(data: d)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Categories', style: PlannerText.titleSmall.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                if (d.categories.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text('No spending in this period.', style: PlannerText.body.copyWith(color: c.muted)),
                  ),
                for (final ct in d.categories)
                  Semantics(
                    label: '${ct.category.label}: ${formatMoney(ct.minor)}, ${(ct.share * 100).round()} percent',
                    excludeSemantics: true,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CategoryGlyph(ct.category, size: 32),
                              const SizedBox(width: 10),
                              Expanded(child: Text(ct.category.label, style: PlannerText.titleSmall.copyWith(color: c.ink))),
                              Text(formatMoney(ct.minor), style: PlannerText.bodyStrong.copyWith(color: c.ink)),
                              SizedBox(
                                width: 48,
                                child: Text('${(ct.share * 100).round()}%',
                                    textAlign: TextAlign.right, style: PlannerText.caption.copyWith(color: c.muted)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ct.share,
                              minHeight: 8,
                              backgroundColor: c.track,
                              color: categoryColor(c, ct.category),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _includeArchived,
            onChanged: (v) => setState(() => _includeArchived = v),
            title: Text('Include archived', style: PlannerText.titleSmall.copyWith(color: c.ink)),
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          ),
        ],
      ),
    );
  }
}

class _SpendChart extends StatelessWidget {
  const _SpendChart({required this.data});
  final InsightsData data;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = data.series;
    final maxV = s.fold(0, (a, b) => a > b ? a : b);
    final top = maxV == 0 ? 100.0 : maxV / 100 * 1.15;
    final peak = data.peakIndex;
    final label = peak < 0
        ? 'No spending in this period'
        : 'Daily spending chart. Highest ${formatMoney(s[peak])} on ${DateFormat('d MMMM').format(data.seriesStart.add(Duration(days: peak)))}';
    final step = (s.length / 4).ceil().clamp(1, 100);

    return Semantics(
      label: label,
      excludeSemantics: true,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: (s.length - 1).toDouble(),
          minY: 0,
          maxY: top,
          gridData: FlGridData(
            drawVerticalLine: false,
            horizontalInterval: top / 3,
            getDrawingHorizontalLine: (_) => FlLine(color: c.border, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            topTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: 1,
                getTitlesWidget: (v, meta) {
                  final i = v.round();
                  if (i != v || (i % step != 0 && i != s.length - 1) || (i != s.length - 1 && s.length - 1 - i < step / 2)) {
                    return const SizedBox.shrink();
                  }
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(DateFormat('d MMM').format(data.seriesStart.add(Duration(days: i))),
                        style: PlannerText.label.copyWith(color: c.muted, fontSize: 11)),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            handleBuiltInTouches: true,
            getTouchedSpotIndicator: (bar, idx) => [
              for (final _ in idx)
                TouchedSpotIndicatorData(
                  FlLine(color: c.ink.withValues(alpha: 0.5), strokeWidth: 1, dashArray: [3, 3]),
                  FlDotData(
                    getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                        radius: 5, color: c.surface, strokeColor: c.accent, strokeWidth: 2.5),
                  ),
                ),
            ],
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => c.ink,
              tooltipBorderRadius: BorderRadius.circular(12),
              getTooltipItems: (spots) => [
                for (final sp in spots)
                  LineTooltipItem(
                    '${formatMoney((sp.y * 100).round())} · ${DateFormat('d MMM').format(data.seriesStart.add(Duration(days: sp.x.round())))}',
                    PlannerText.label.copyWith(color: c.bg),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < s.length; i++) FlSpot(i.toDouble(), s[i] / 100)],
              isCurved: true,
              curveSmoothness: 0.2,
              preventCurveOverShooting: true,
              color: c.accent,
              barWidth: 2.5,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [c.accent.withValues(alpha: 0.22), c.accent.withValues(alpha: 0)],
                ),
              ),
            ),
          ],
        ),
        duration: context.motion(Motion.slow),
      ),
    );
  }
}
