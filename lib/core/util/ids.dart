import 'package:uuid/uuid.dart';

const _uuid = Uuid();

String newId() => _uuid.v4();

/// Overridable clock, so tests can pin "now".
typedef Clock = DateTime Function();
DateTime systemClock() => DateTime.now();
