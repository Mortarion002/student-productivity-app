import 'package:intl/intl.dart';

final _whole = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 0);
final _exact = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

/// ₹1,250 or ₹1,250.50 — paise are shown only when non-zero.
String formatMoney(int minor) {
  if (minor % 100 == 0) return _whole.format(minor ~/ 100);
  return _exact.format(minor / 100);
}

/// Rounded to whole rupees, for big hero numbers and chart labels.
String formatMoneyShort(int minor) => _whole.format((minor / 100).round());

/// Parses user input like "1,250.5" or "₹ 99" into paise. Returns null when invalid,
/// negative, or with more than two decimals.
int? parseMoney(String input) {
  final s = input.replaceAll(RegExp(r'[₹,\s]'), '');
  if (s.isEmpty) return null;
  final m = RegExp(r'^(\d{0,9})(?:\.(\d{0,2}))?$').firstMatch(s);
  if (m == null) return null;
  final rupees = m.group(1)!.isEmpty ? 0 : int.parse(m.group(1)!);
  final frac = (m.group(2) ?? '').padRight(2, '0');
  return rupees * 100 + int.parse(frac);
}

/// Rupees (possibly fractional, from the old JSON data) → paise without float drift.
int rupeesToMinor(num rupees) => (rupees * 100).round();

/// Paise → editable text: "1250" or "1250.5".
String minorToInput(int minor) {
  if (minor % 100 == 0) return '${minor ~/ 100}';
  final s = (minor / 100).toStringAsFixed(2);
  return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
}
