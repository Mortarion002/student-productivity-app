import 'package:flutter_test/flutter_test.dart';
import 'package:student_planner/core/model/models.dart';
import 'package:student_planner/core/util/dates.dart';
import 'package:student_planner/core/util/money.dart';

void main() {
  group('money', () {
    test('parses rupees and paise', () {
      expect(parseMoney('120'), 12000);
      expect(parseMoney('1,250.5'), 125050);
      expect(parseMoney('₹ 99.99'), 9999);
      expect(parseMoney('.5'), 50);
      expect(parseMoney('0'), 0);
    });
    test('rejects invalid input', () {
      expect(parseMoney(''), isNull);
      expect(parseMoney('abc'), isNull);
      expect(parseMoney('-5'), isNull);
      expect(parseMoney('1.234'), isNull);
      expect(parseMoney('1.2.3'), isNull);
    });
    test('formats with Indian grouping and optional paise', () {
      expect(formatMoney(12000), '₹120');
      expect(formatMoney(12345600), '₹1,23,456');
      expect(formatMoney(125050), '₹1,250.50');
    });
    test('converts old float rupees without drift', () {
      expect(rupeesToMinor(0.1 + 0.2), 30);
      expect(rupeesToMinor(19.99), 1999);
    });
    test('round-trips edit text', () {
      expect(minorToInput(125050), '1250.5');
      expect(minorToInput(9999), '99.99');
      expect(minorToInput(12000), '120');
      expect(parseMoney(minorToInput(125050)), 125050);
    });
  });

  group('dates', () {
    test('dayKey round trip uses the local day', () {
      final d = DateTime(2026, 1, 31, 23, 59);
      expect(dayKey(d), '2026-01-31');
      expect(parseDayKey('2026-01-31'), DateTime(2026, 1, 31));
      expect(parseDayKey('garbage'), isNull);
    });
    test('relative labels', () {
      final now = DateTime(2026, 12, 20, 10); // Sunday
      expect(relativeDay(DateTime(2026, 12, 20), now), 'Today');
      expect(relativeDay(DateTime(2026, 12, 21), now), 'Tomorrow');
      expect(relativeDay(DateTime(2026, 12, 19), now), 'Yesterday');
      expect(relativeDay(DateTime(2026, 12, 23), now), 'Wed');
      expect(relativeDay(DateTime(2026, 1, 12), now), '12 Jan');
      expect(relativeDay(DateTime(2025, 1, 12), now), '12 Jan 2025');
    });
    test('week starts on Monday', () {
      expect(startOfWeek(DateTime(2026, 12, 20)), DateTime(2026, 12, 14));
      expect(startOfWeek(DateTime(2026, 12, 14, 8)), DateTime(2026, 12, 14));
    });
    test('daysBetween ignores DST and time of day', () {
      expect(daysBetween(DateTime(2026, 3, 1, 23), DateTime(2026, 3, 2, 1)), 1);
    });
  });

  test('overdue compares calendar days, not time of day', () {
    final now = DateTime(2026, 12, 20, 18);
    Task t(DateTime? due, [TaskStatus s = TaskStatus.todo]) => Task(
        id: 'x', title: 'x', dueOn: due, status: s, createdAt: now, updatedAt: now);
    expect(t(DateTime(2026, 12, 20)).isOverdue(now), isFalse);
    expect(t(DateTime(2026, 12, 19)).isOverdue(now), isTrue);
    expect(t(DateTime(2026, 12, 19), TaskStatus.done).isOverdue(now), isFalse);
    expect(t(null).isOverdue(now), isFalse);
  });

  test('category parse accepts old display names', () {
    expect(ExpenseCategory.parse('Food'), ExpenseCategory.food);
    expect(ExpenseCategory.parse('books'), ExpenseCategory.books);
    expect(ExpenseCategory.parse('Rent'), ExpenseCategory.other);
    expect(ExpenseCategory.parse(null), ExpenseCategory.other);
  });
}
