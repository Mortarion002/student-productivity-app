import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';
import 'routes.dart';

Future<void> showQuickAdd(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheetContext) {
      final c = sheetContext.colors;
      Widget tile(String label, IconData icon, Color bg, String route) => Expanded(
            child: Semantics(
              button: true,
              label: 'New ${label.toLowerCase()}',
              excludeSemantics: true,
              child: Material(
                color: bg,
                borderRadius: BorderRadius.circular(Radii.tile),
                child: InkWell(
                  borderRadius: BorderRadius.circular(Radii.tile),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push(route);
                  },
                  child: SizedBox(
                    height: 104,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(icon, size: 28, color: c.ink),
                        const SizedBox(height: 10),
                        Text(label, style: PlannerText.titleSmall.copyWith(color: c.ink, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.screen, 0, Space.screen, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add something', style: PlannerText.title.copyWith(color: c.ink)),
              const SizedBox(height: 2),
              Text('It goes straight into the right place.',
                  style: PlannerText.caption.copyWith(color: c.muted)),
              const SizedBox(height: 18),
              Row(
                children: [
                  tile('Task', Icons.check_box_outlined, c.tileGreen, Routes.newTask),
                  const SizedBox(width: 10),
                  tile('Note', Icons.sticky_note_2_outlined, c.tileBlue, Routes.newNote),
                  const SizedBox(width: 10),
                  tile('Expense', Icons.currency_rupee_rounded, c.tileOrange, Routes.newExpense),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
