import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:student_planner/core/data/note_repository.dart';
import 'package:student_planner/core/db/app_database.dart';

bool _ffiReady = false;

Future<AppDatabase> openTestDb() async {
  if (!_ffiReady) {
    sqfliteFfiInit();
    _ffiReady = true;
  }
  return AppDatabase.open(databaseFactoryFfi, inMemoryDatabasePath);
}

Future<FileStore> tempFileStore() async =>
    FileStore(await Directory.systemTemp.createTemp('planner_test_'));

/// A controllable clock.
class FakeClock {
  FakeClock(this.now);
  DateTime now;
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}
