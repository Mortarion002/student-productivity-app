import 'package:intl/intl.dart';

/// Midnight of [d]'s local calendar day.
DateTime dateOnly(DateTime d) {
  final l = d.isUtc ? d.toLocal() : d;
  return DateTime(l.year, l.month, l.day);
}

/// `yyyy-MM-dd` for a local calendar day.
String dayKey(DateTime d) {
  final l = dateOnly(d);
  return '${l.year.toString().padLeft(4, '0')}-'
      '${l.month.toString().padLeft(2, '0')}-'
      '${l.day.toString().padLeft(2, '0')}';
}

DateTime? parseDayKey(String? s) {
  if (s == null || s.isEmpty) return null;
  final p = s.split('-');
  if (p.length != 3) return null;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month);
DateTime startOfNextMonth(DateTime d) => DateTime(d.year, d.month + 1);

/// Monday of [d]'s week.
DateTime startOfWeek(DateTime d) {
  final day = dateOnly(d);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day)
        .difference(DateTime.utc(a.year, a.month, a.day))
        .inDays;

/// "Today", "Tomorrow", "Yesterday", weekday within a week, else "12 Jan" (or "12 Jan 2025").
String relativeDay(DateTime day, DateTime now) {
  final diff = daysBetween(now, day);
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Tomorrow';
  if (diff == -1) return 'Yesterday';
  if (diff > 1 && diff < 7) return DateFormat('EEE').format(day);
  if (day.year == now.year) return DateFormat('d MMM').format(day);
  return DateFormat('d MMM y').format(day);
}

/// Day header for grouped lists: "Today", "Yesterday", "Mon 12 Jan".
String dayHeader(DateTime day, DateTime now) {
  final diff = daysBetween(now, day);
  if (diff == 0) return 'Today';
  if (diff == -1) return 'Yesterday';
  if (day.year == now.year) return DateFormat('EEE d MMM').format(day);
  return DateFormat('EEE d MMM y').format(day);
}

String greeting(DateTime now) {
  final h = now.hour;
  if (h < 5) return 'Good night';
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}
