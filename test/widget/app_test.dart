import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:student_planner/app/app.dart';
import 'package:student_planner/core/data/note_repository.dart';
import 'package:student_planner/core/data/settings_repository.dart';
import 'package:student_planner/core/db/app_database.dart';
import 'package:student_planner/core/model/models.dart';
import 'package:student_planner/core/providers.dart';
import 'package:student_planner/ui/glass_nav.dart';

final fixedNow = DateTime(2026, 12, 20, 18, 30);

class Harness {
  Harness(this.db, this.files, this.container);
  final AppDatabase db;
  final FileStore files;
  final ProviderContainer container;
}

Future<Harness> pumpApp(WidgetTester tester,
    {ThemeMode? theme, Future<void> Function(ProviderContainer c)? seed, Size size = const Size(1170, 2532), double textScale = 1}) async {
  sqfliteFfiInit();
  SharedPreferences.setMockInitialValues({if (theme != null) 'theme_mode': theme.name});
  final prefs = await SharedPreferences.getInstance();
  final db = await AppDatabase.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
  final files = FileStore(Directory.systemTemp.createTempSync('widget_'));
  final container = ProviderContainer(overrides: [
    databaseProvider.overrideWithValue(db),
    fileStoreProvider.overrideWithValue(files),
    settingsRepositoryProvider.overrideWithValue(SettingsRepository(prefs)),
    clockProvider.overrideWithValue(() => fixedNow),
  ]);
  if (seed != null) await seed(container);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const PlannerApp()));
  await tester.pumpAndSettle();
  addTearDown(() async {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await db.close();
  });
  return Harness(db, files, container);
}

Finder navTab(String label) => find.descendant(of: find.byType(GlassNavBar), matching: find.text(label));

void main() {
  testWidgets('boots to Home with the glass nav and four tabs', (tester) async {
    await pumpApp(tester);
    expect(find.text('Good evening'), findsOneWidget);
    expect(find.byType(GlassNavBar), findsOneWidget);
    for (final t in ['Home', 'Planner', 'Notes', 'Money']) {
      expect(navTab(t), findsOneWidget);
    }
    expect(find.text('Nothing due today'), findsOneWidget);
  });

  testWidgets('add a task from the Planner tab; nav hides on the editor', (tester) async {
    await pumpApp(tester);
    await tester.tap(navTab('Planner'));
    await tester.pumpAndSettle();
    expect(find.text('Planner'), findsWidgets);
    expect(find.bySemanticsLabel('New task'), findsOneWidget);

    await tester.tap(find.byType(GlassActionButton));
    await tester.pumpAndSettle();
    expect(find.text('New task'), findsOneWidget);
    expect(find.byType(GlassNavBar).hitTestable(), findsNothing);

    final save = find.widgetWithText(FilledButton, 'Add task');
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'disabled until a title is typed');
    await tester.enterText(find.byType(TextField).first, 'Lab report');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Lab report'), findsOneWidget);
    expect(find.byType(GlassNavBar).hitTestable(), findsOneWidget);
  });

  testWidgets('back from a tab root goes to Home', (tester) async {
    await pumpApp(tester);
    await tester.tap(navTab('Money'));
    await tester.pumpAndSettle();
    expect(find.text('Expenses'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Good evening'), findsOneWidget);
  });

  testWidgets('quick add sheet opens from Home and leads to the expense editor', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byType(GlassActionButton));
    await tester.pumpAndSettle();
    expect(find.text('Add something'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('New expense'));
    await tester.pumpAndSettle();
    expect(find.text('New expense'), findsOneWidget);

    final save = find.widgetWithText(FilledButton, 'Add expense');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, '12.345');
    await tester.pump();
    expect(find.text('Use a number with up to 2 decimals'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '120.50');
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    // Back on Home: the new expense shows in Recent spending and the month tile.
    expect(find.text('₹120.50'), findsOneWidget);
  });

  testWidgets('swipe to delete a task shows Undo that restores it', (tester) async {
    await pumpApp(tester, seed: (c) async {
      await c.read(taskRepositoryProvider).create(title: 'Swipe me', dueOn: DateTime(2026, 12, 22));
    });
    await tester.tap(navTab('Planner'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Swipe me'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Swipe me'), findsNothing);
    expect(find.text('Task deleted'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Swipe me'), findsOneWidget);
  });

  testWidgets('tab keeps its state when switching away and back', (tester) async {
    await pumpApp(tester, seed: (c) async {
      final repo = c.read(taskRepositoryProvider);
      await repo.create(title: 'Open one');
      await repo.create(title: 'Finished', status: TaskStatus.done);
    });
    await tester.tap(navTab('Planner'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Upcoming, 1'));
    await tester.pumpAndSettle();
    expect(find.text('Finished'), findsNothing);
    await tester.tap(navTab('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(navTab('Planner'));
    await tester.pumpAndSettle();
    expect(find.text('Open one'), findsOneWidget);
    expect(find.text('Finished'), findsNothing);
  });

  testWidgets('settings opens from Home and switches theme live', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'.toUpperCase()), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    final ctx = tester.element(find.text('Theme'));
    expect(Theme.of(ctx).brightness, Brightness.dark);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Good evening'), findsOneWidget);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('every tab renders in ${mode.name} mode with data', (tester) async {
      await pumpApp(tester, theme: mode, seed: (c) async {
        await c.read(taskRepositoryProvider).create(title: 'Read chapter', dueOn: DateTime(2026, 12, 20), course: 'BIO');
        await c.read(expenseRepositoryProvider)
            .create(amountMinor: 25000, category: ExpenseCategory.food, note: 'Canteen', spentOn: DateTime(2026, 12, 19));
        final notes = c.read(noteRepositoryProvider);
        await notes.save(notes.newDraft().copyWith(title: 'Cell biology', plainText: 'Mitochondria'));
      });
      for (final tab in ['Planner', 'Notes', 'Money', 'Home']) {
        await tester.tap(navTab(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Read chapter'), findsOneWidget);
      await tester.tap(find.text('Spent'));
      await tester.pumpAndSettle();
      expect(find.text('Insights'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('create a note with the rich editor and open its detail', (tester) async {
    await pumpApp(tester);
    await tester.tap(navTab('Notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GlassActionButton));
    await tester.pumpAndSettle();
    expect(find.text('New note'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Cell biology');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    // Saving a new note opens its detail page.
    expect(find.text('Cell biology'), findsOneWidget);
    expect(find.byTooltip('Edit note'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Cell biology'), findsOneWidget);
    expect(find.byType(GlassNavBar).hitTestable(), findsOneWidget);
  });

  testWidgets('tabs render at 200% text size without overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester, seed: (c) async {
      await c.read(taskRepositoryProvider).create(title: 'A rather long task title that wraps', dueOn: DateTime(2026, 12, 20), course: 'PHYSICS 101');
      await c.read(expenseRepositoryProvider)
          .create(amountMinor: 1234500, category: ExpenseCategory.college, note: 'Semester fees', spentOn: DateTime(2026, 12, 19));
    });
    for (final tab in ['Planner', 'Notes', 'Money', 'Home']) {
      await tester.tap(navTab(tab).evaluate().isEmpty ? find.bySemanticsLabel(RegExp('^$tab, tab')) : navTab(tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
  });
}
