import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'app/app.dart';
import 'core/data/note_repository.dart';
import 'core/data/settings_repository.dart';
import 'core/db/app_database.dart';
import 'core/legacy/legacy_importer.dart';
import 'core/providers.dart';
import 'features/info/info_screens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final settings = SettingsRepository(prefs);
  final dbDir = await getDatabasesPath();
  final db = await AppDatabase.open(databaseFactory, p.join(dbDir, 'student_planner.db'));
  final files = FileStore(await getApplicationDocumentsDirectory());

  if (!settings.legacyImportDone) {
    try {
      final report = await LegacyImporter(
        db: db,
        files: files,
        factory: databaseFactory,
        rkStoragePath: p.join(dbDir, 'RKStorage'),
      ).run();
      debugPrint('Legacy import: $report');
      if (report.theme != null) await settings.setThemeMode(report.theme!);
      await settings.setLegacyImportDone();
    } catch (e, s) {
      // Leave the flag unset so the import is retried on next launch.
      debugPrint('Legacy import failed: $e\n$s');
    }
  }

  var version = '';
  try {
    version = (await PackageInfo.fromPlatform()).version;
  } catch (_) {}

  runApp(ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      fileStoreProvider.overrideWithValue(files),
      settingsRepositoryProvider.overrideWithValue(settings),
      if (version.isNotEmpty) appVersionProvider.overrideWithValue(version),
    ],
    child: const PlannerApp(),
  ));
}
