import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/home/home_screen.dart';
import '../features/info/info_screens.dart';
import '../features/insights/insights_screen.dart';
import '../features/money/expense_editor_screen.dart';
import '../features/money/money_screen.dart';
import '../features/notes/note_detail_screen.dart';
import '../features/notes/note_editor_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/planner/planner_screen.dart';
import '../features/planner/task_editor_screen.dart';
import '../features/settings/settings_screen.dart';
import 'routes.dart';
import 'shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter buildRouter({String initialLocation = Routes.home}) {
  GoRoute pushed(String path, Widget Function(GoRouterState s) build) => GoRoute(
        path: path,
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, s) => build(s),
      );

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/', redirect: (_, _) => Routes.home),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.planner, builder: (_, _) => const PlannerScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.notes, builder: (_, _) => const NotesScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: Routes.money, builder: (_, _) => const MoneyScreen()),
          ]),
        ],
      ),
      pushed(Routes.newTask, (_) => const TaskEditorScreen()),
      pushed('/task/:id', (s) => TaskEditorScreen(taskId: s.pathParameters['id'])),
      pushed(Routes.newNote, (_) => const NoteEditorScreen()),
      pushed('/note/:id', (s) => NoteDetailScreen(noteId: s.pathParameters['id']!)),
      pushed('/note/:id/edit', (s) => NoteEditorScreen(noteId: s.pathParameters['id'])),
      pushed(Routes.newExpense, (_) => const ExpenseEditorScreen()),
      pushed('/expense/:id', (s) => ExpenseEditorScreen(expenseId: s.pathParameters['id'])),
      pushed(Routes.insights, (_) => const InsightsScreen()),
      pushed(Routes.settings, (_) => const SettingsScreen()),
      pushed(Routes.help, (_) => const HelpScreen()),
      pushed(Routes.about, (_) => const AboutScreen()),
    ],
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  final r = buildRouter();
  ref.onDispose(r.dispose);
  return r;
});
