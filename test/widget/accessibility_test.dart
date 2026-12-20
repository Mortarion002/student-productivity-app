import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:student_planner/core/model/models.dart';
import 'package:student_planner/core/providers.dart';
import 'package:student_planner/ui/glass_nav.dart';

import 'app_test.dart' show pumpApp, fixedNow;

Future<void> seedAll(ProviderContainer c) async {
  final tasks = c.read(taskRepositoryProvider);
  await tasks.create(title: 'Finish the organic chemistry lab report with all graphs', dueOn: fixedNow, course: 'CHEM 201');
  await tasks.create(title: 'Overdue reading', dueOn: DateTime(2026, 12, 18), priority: Priority.high);
  await tasks.create(title: 'Done thing', status: TaskStatus.done);
  final money = c.read(expenseRepositoryProvider);
  await money.create(amountMinor: 1234500, category: ExpenseCategory.college, note: 'Semester exam and bus fees', spentOn: fixedNow);
  await money.create(amountMinor: 5000, category: ExpenseCategory.food, spentOn: DateTime(2026, 12, 1));
  final notes = c.read(noteRepositoryProvider);
  await notes.save(notes.newDraft().copyWith(title: 'A rather long note title that wraps', plainText: 'Some body text'));
}

Finder tabButton(int i) => find.descendant(of: find.byType(GlassNavBar), matching: find.byType(GestureDetector)).at(i);

Future<void> visitEverything(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.tap(tabButton(i));
    await tester.pumpAndSettle();
    // Open the screen behind + for this tab, then come back.
    if (i > 0) {
      await tester.tap(find.byType(GlassActionButton));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      final discard = find.text('Discard');
      if (discard.evaluate().isNotEmpty) {
        await tester.tap(discard.last);
        await tester.pumpAndSettle();
      }
    }
  }
}

void main() {
  // Layout overflows throw in tests, so simply visiting every screen is the check.
  testWidgets('small phone (320 dp) at 200% text: every tab and editor lays out', (tester) async {
    await pumpApp(tester, seed: seedAll, size: const Size(960, 2000), textScale: 2);
    await visitEverything(tester);
  });

  testWidgets('large phone at 130% text in dark mode lays out', (tester) async {
    await pumpApp(tester, theme: ThemeMode.dark, seed: seedAll, textScale: 1.3);
    await visitEverything(tester);
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('tap targets and labels meet Android guidelines (${mode.name})', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpApp(tester, theme: mode, seed: seedAll);
      for (var i = 0; i < 4; i++) {
        await tester.tap(tabButton(i));
        await tester.pumpAndSettle();
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
      handle.dispose();
    });
  }
}
