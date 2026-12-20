import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import '../ui/glass_nav.dart';
import 'quick_add.dart';
import 'routes.dart';

const kTabs = [
  GlassTab('Home', Icons.home_outlined, Icons.home_rounded),
  GlassTab('Planner', Icons.check_box_outlined, Icons.check_box_rounded),
  GlassTab('Notes', Icons.sticky_note_2_outlined, Icons.sticky_note_2_rounded),
  GlassTab('Money', Icons.currency_rupee_rounded, Icons.currency_rupee_rounded),
];

/// Hosts the four tab navigators with the floating glass nav and + button.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  void _select(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  void _primaryAction(BuildContext context) {
    switch (shell.currentIndex) {
      case 1:
        context.push(Routes.newTask);
      case 2:
        context.push(Routes.newNote);
      case 3:
        context.push(Routes.newExpense);
      default:
        showQuickAdd(context);
    }
  }

  static String actionLabel(int index) => switch (index) {
        1 => 'New task',
        2 => 'New note',
        3 => 'New expense',
        _ => 'Add task, note or expense',
      };

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final keyboardOpen = mq.viewInsets.bottom > 0;
    final bottom = mq.padding.bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
      ),
      child: PopScope(
        canPop: shell.currentIndex == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && shell.currentIndex != 0) shell.goBranch(0);
        },
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Stack(
            children: [
              Positioned.fill(child: shell),
              AnimatedPositioned(
                duration: context.motion(Motion.standard),
                curve: Motion.standardCurve,
                left: 16,
                right: 16,
                bottom: keyboardOpen ? -(66 + 16 + bottom + 24) : 16 + bottom,
                child: Row(
                  children: [
                    Expanded(
                      child: GlassNavBar(
                        tabs: kTabs,
                        currentIndex: shell.currentIndex,
                        onSelect: _select,
                      ),
                    ),
                    const SizedBox(width: 10),
                    GlassActionButton(
                      label: actionLabel(shell.currentIndex),
                      onTap: () => _primaryAction(context),
                      onLongPress: () => showQuickAdd(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
