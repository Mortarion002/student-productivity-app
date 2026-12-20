import '../model/models.dart';
import '../util/dates.dart';

int sumMinor(Iterable<Expense> es) => es.fold(0, (s, e) => s + e.amountMinor);

/// Expenses whose local spend day falls in [from, to) (days).
Iterable<Expense> inDayRange(Iterable<Expense> es, DateTime from, DateTime to,
        {bool includeArchived = false}) =>
    es.where((e) =>
        (includeArchived || !e.archived) &&
        !e.spentOn.isBefore(from) &&
        e.spentOn.isBefore(to));

int monthTotal(Iterable<Expense> es, DateTime month, {bool includeArchived = false}) =>
    sumMinor(inDayRange(es, startOfMonth(month), startOfNextMonth(month),
        includeArchived: includeArchived));

class CategoryTotal {
  const CategoryTotal(this.category, this.minor, this.share);
  final ExpenseCategory category;
  final int minor;

  /// 0..1 of the total.
  final double share;
}

List<CategoryTotal> categoryTotals(Iterable<Expense> es) {
  final totals = <ExpenseCategory, int>{};
  for (final e in es) {
    totals[e.category] = (totals[e.category] ?? 0) + e.amountMinor;
  }
  final all = totals.values.fold(0, (a, b) => a + b);
  final list = [
    for (final entry in totals.entries)
      if (entry.value > 0) CategoryTotal(entry.key, entry.value, all == 0 ? 0 : entry.value / all),
  ]..sort((a, b) => b.minor.compareTo(a.minor));
  return list;
}

class DayGroup {
  const DayGroup(this.day, this.items);
  final DateTime day;
  final List<Expense> items;
  int get total => sumMinor(items);
}

/// Groups by local spend day, newest day first, keeping input order inside a day.
List<DayGroup> groupByDay(Iterable<Expense> es) {
  final map = <DateTime, List<Expense>>{};
  for (final e in es) {
    map.putIfAbsent(e.spentOn, () => []).add(e);
  }
  final days = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return [for (final d in days) DayGroup(d, map[d]!)];
}

enum InsightRange {
  week('7 days'),
  days30('30 days'),
  month('Month'),
  all('All');

  const InsightRange(this.label);
  final String label;
}

class InsightsData {
  const InsightsData({
    required this.total,
    required this.count,
    required this.dailyAverage,
    required this.seriesStart,
    required this.series,
    required this.categories,
    required this.periodLabel,
  });

  final int total;
  final int count;
  final int dailyAverage;
  final DateTime seriesStart;

  /// One value (paise) per day from [seriesStart].
  final List<int> series;
  final List<CategoryTotal> categories;
  final String periodLabel;

  int get average => count == 0 ? 0 : (total / count).round();
  int get peakIndex {
    var best = -1, bestV = 0;
    for (var i = 0; i < series.length; i++) {
      if (series[i] > bestV) {
        bestV = series[i];
        best = i;
      }
    }
    return best;
  }
}

List<int> dailySeries(Iterable<Expense> es, DateTime start, int days) {
  final out = List<int>.filled(days, 0);
  for (final e in es) {
    final i = daysBetween(start, e.spentOn);
    if (i >= 0 && i < days) out[i] += e.amountMinor;
  }
  return out;
}

InsightsData computeInsights(
  List<Expense> all, {
  required InsightRange range,
  required DateTime month,
  required DateTime now,
  bool includeArchived = false,
}) {
  final today = dateOnly(now);
  final tomorrow = today.add(const Duration(days: 1));
  final visible = all.where((e) => includeArchived || !e.archived).toList();

  late DateTime from, to, chartStart;
  late int chartDays, avgDays;
  late String label;
  switch (range) {
    case InsightRange.week:
      from = today.subtract(const Duration(days: 6));
      to = tomorrow;
      chartStart = from;
      chartDays = avgDays = 7;
      label = 'Last 7 days';
    case InsightRange.days30:
      from = today.subtract(const Duration(days: 29));
      to = tomorrow;
      chartStart = from;
      chartDays = avgDays = 30;
      label = 'Last 30 days';
    case InsightRange.month:
      from = startOfMonth(month);
      to = startOfNextMonth(month);
      chartStart = from;
      chartDays = daysBetween(from, to);
      final isCurrent = from.year == today.year && from.month == today.month;
      avgDays = isCurrent ? today.day : chartDays;
      label = 'This month';
    case InsightRange.all:
      final earliest = visible.isEmpty
          ? today
          : visible.map((e) => e.spentOn).reduce((a, b) => a.isBefore(b) ? a : b);
      from = earliest.isAfter(today) ? today : earliest;
      to = visible.isEmpty
          ? tomorrow
          : [tomorrow, ...visible.map((e) => e.spentOn.add(const Duration(days: 1)))]
              .reduce((a, b) => a.isAfter(b) ? a : b);
      chartStart = today.subtract(const Duration(days: 29));
      chartDays = 30;
      avgDays = daysBetween(from, tomorrow).clamp(1, 1 << 30);
      label = 'All time';
  }
  final inRange = inDayRange(visible, from, to, includeArchived: true).toList();
  final total = sumMinor(inRange);
  return InsightsData(
    total: total,
    count: inRange.length,
    dailyAverage: avgDays <= 0 ? 0 : (total / avgDays).round(),
    seriesStart: chartStart,
    series: dailySeries(visible, chartStart, chartDays),
    categories: categoryTotals(inRange),
    periodLabel: label,
  );
}
