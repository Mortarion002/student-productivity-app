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
        pageBuilder: (context, s) => smoothPage(s, build(s)),
      );

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: initialLocation,
    routes: [
      GoRoute(path: '/', redirect: (_, _) => Routes.home),
      StatefulShellRoute(
        builder: (context, state, shell) => AppShell(shell: shell),
        navigatorContainerBuilder: (context, shell, children) =>
            FadingBranchContainer(currentIndex: shell.currentIndex, children: children),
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

/// Pushed screens rise a little and fade in (no hard cut, no full-width slide).
/// The incoming page is cached as one layer during the transition.
CustomTransitionPage<void> smoothPage(GoRouterState s, Widget child) => CustomTransitionPage<void>(
      key: s.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 240),
      transitionsBuilder: (context, animation, secondary, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(curved),
            child: child,
          ),
        );
      },
    );

/// Keeps every tab alive (like IndexedStack) but cross-fades and slides
/// slightly in the direction of travel when the tab changes.
class FadingBranchContainer extends StatefulWidget {
  const FadingBranchContainer({super.key, required this.currentIndex, required this.children});
  final int currentIndex;
  final List<Widget> children;

  @override
  State<FadingBranchContainer> createState() => _FadingBranchContainerState();
}

class _FadingBranchContainerState extends State<FadingBranchContainer> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  late int _prev = widget.currentIndex;

  @override
  void didUpdateWidget(FadingBranchContainer old) {
    super.didUpdateWidget(old);
    if (old.currentIndex != widget.currentIndex) {
      _prev = old.currentIndex;
      if (MediaQuery.disableAnimationsOf(context)) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dir = widget.currentIndex >= _prev ? 1.0 : -1.0;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_c.value);
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              _branch(i, t, dir),
          ],
        );
      },
    );
  }

  Widget _branch(int i, double t, double dir) {
    final active = i == widget.currentIndex;
    final leaving = i == _prev && !active && t < 1;
    final visible = active || leaving;
    final opacity = active ? t : (leaving ? 1 - t : 0.0);
    final dx = active ? (1 - t) * 24 * dir : (leaving ? -t * 24 * dir : 0.0);
    return Offstage(
      offstage: !visible,
      child: TickerMode(
        enabled: active,
        child: IgnorePointer(
          ignoring: !active,
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.translate(offset: Offset(dx, 0), child: widget.children[i]),
          ),
        ),
      ),
    );
  }
}
