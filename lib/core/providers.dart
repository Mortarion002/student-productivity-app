import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/expense_repository.dart';
import 'data/note_repository.dart';
import 'data/settings_repository.dart';
import 'data/task_repository.dart';
import 'db/app_database.dart';
import 'model/models.dart';
import 'util/ids.dart';

/// Overridden in main() and in tests.
final databaseProvider =
    Provider<AppDatabase>((ref) => throw UnimplementedError('databaseProvider'));
final fileStoreProvider =
    Provider<FileStore>((ref) => throw UnimplementedError('fileStoreProvider'));
final settingsRepositoryProvider = Provider<SettingsRepository>(
    (ref) => throw UnimplementedError('settingsRepositoryProvider'));
final clockProvider = Provider<Clock>((ref) => systemClock);

final taskRepositoryProvider = Provider(
    (ref) => TaskRepository(ref.watch(databaseProvider), clock: ref.watch(clockProvider)));
final expenseRepositoryProvider = Provider((ref) =>
    ExpenseRepository(ref.watch(databaseProvider), clock: ref.watch(clockProvider)));
final noteRepositoryProvider = Provider((ref) => NoteRepository(
    ref.watch(databaseProvider), ref.watch(fileStoreProvider),
    clock: ref.watch(clockProvider)));

final tasksProvider =
    StreamProvider<List<Task>>((ref) => ref.watch(taskRepositoryProvider).watchAll());
final expensesProvider = StreamProvider<List<Expense>>(
    (ref) => ref.watch(expenseRepositoryProvider).watchAll());
final notesProvider =
    StreamProvider<List<Note>>((ref) => ref.watch(noteRepositoryProvider).watchAll());

final taskProvider = StreamProvider.family<Task?, String>(
    (ref, id) => ref.watch(taskRepositoryProvider).watch(id));
final expenseProvider = StreamProvider.family<Expense?, String>(
    (ref, id) => ref.watch(expenseRepositoryProvider).watch(id));
final noteProvider = StreamProvider.family<Note?, String>(
    (ref, id) => ref.watch(noteRepositoryProvider).watch(id));

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ref.watch(settingsRepositoryProvider).themeMode;

  Future<void> set(ThemeMode m) async {
    state = m;
    await ref.read(settingsRepositoryProvider).setThemeMode(m);
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);
