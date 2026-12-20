import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/model/models.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';

/// White card with a 1 dp border and an optional tap target.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.color,
    this.padding = const EdgeInsets.all(Space.card),
    this.radius = Radii.card,
    this.bordered = true,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool bordered;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: bordered ? BorderSide(color: c.border) : BorderSide.none,
    );
    Widget content = Padding(padding: padding, child: child);
    if (onTap != null || onLongPress != null) {
      content = InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        customBorder: shape,
        child: content,
      );
    }
    return Semantics(
      label: semanticLabel,
      button: onTap != null,
      child: Material(color: color ?? c.surface, shape: shape, clipBehavior: Clip.antiAlias, child: content),
    );
  }
}

/// Large screen title used at the top of the four tab screens.
class TabHeader extends StatelessWidget {
  const TabHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.screen, 12, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: PlannerText.headline.copyWith(color: c.ink)),
                ),
                if (subtitle != null)
                  Text(subtitle!, style: PlannerText.caption.copyWith(color: c.muted)),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// App bar for pushed screens: 48 dp back button and a small title.
PreferredSizeWidget pushedAppBar(BuildContext context, String title,
    {List<Widget>? actions}) {
  return AppBar(
    toolbarHeight: 64,
    leading: IconButton(
      tooltip: 'Back',
      icon: const Icon(Icons.arrow_back_rounded),
      onPressed: () => Navigator.of(context).maybePop(),
    ),
    title: Text(title),
    actions: [...?actions, const SizedBox(width: 4)],
  );
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.actionLabel, this.onAction, this.color});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title,
                  style: PlannerText.titleSmall.copyWith(color: color ?? c.ink, fontWeight: FontWeight.w700)),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(foregroundColor: c.accentInk),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class Overline extends StatelessWidget {
  const Overline(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: PlannerText.overline.copyWith(color: color ?? context.colors.muted));
}

/// Single-select chips with optional count badges and a 48 dp hit area.
class FilterChipRow<T> extends StatelessWidget {
  const FilterChipRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    required this.label,
    this.count,
    this.leading,
    this.padding = const EdgeInsets.symmetric(horizontal: Space.screen),
  });

  final List<T> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final String Function(T) label;
  final int Function(T)? count;
  final Widget? Function(T, bool selected)? leading;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final o = options[i];
          final sel = o == selected;
          final n = count?.call(o);
          final lead = leading?.call(o, sel);
          return Semantics(
            selected: sel,
            button: true,
            inMutuallyExclusiveGroup: true,
            label: n == null ? label(o) : '${label(o)}, $n',
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                HapticFeedback.selectionClick();
                onSelected(o);
              },
              child: Center(
                child: AnimatedContainer(
                  duration: context.motion(Motion.fast),
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: ShapeDecoration(
                    color: sel ? c.lime : c.surface,
                    shape: StadiumBorder(
                        side: BorderSide(color: sel ? const Color(0xFF141414) : c.border, width: sel ? 1.5 : 1)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (lead != null) ...[lead, const SizedBox(width: 6)],
                      Text(label(o),
                          style: PlannerText.label.copyWith(
                              fontSize: 13, color: sel ? const Color(0xFF141414) : c.ink, fontWeight: sel ? FontWeight.w700 : FontWeight.w600)),
                      if (n != null) ...[
                        const SizedBox(width: 6),
                        Text('$n',
                            style: PlannerText.label.copyWith(
                                fontSize: 13,
                                fontFeatures: kTabular,
                                color: sel ? const Color(0xB3141414) : c.muted)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Pill-shaped segmented control.
class SegmentedControl<T> extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    required this.label,
    this.semanticLabel,
    this.background,
  });

  final List<T> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final String Function(T) label;
  final String? semanticLabel;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: semanticLabel,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: background ?? c.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        child: Row(
          children: [
            for (final o in options)
              Expanded(
                child: Semantics(
                  selected: o == selected,
                  button: true,
                  inMutuallyExclusiveGroup: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChanged(o);
                    },
                    child: AnimatedContainer(
                      duration: context.motion(Motion.fast),
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: o == selected ? c.ink : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        label(o),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: PlannerText.label.copyWith(
                            fontSize: 14, color: o == selected ? c.bg : c.ink),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.value,
    this.size = 64,
    this.stroke = 7,
    required this.color,
    required this.track,
    this.child,
  });

  final double value;
  final double size;
  final double stroke;
  final Color color;
  final Color track;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.clamp(0, 1)),
      duration: context.motion(Motion.slow),
      curve: Motion.standardCurve,
      builder: (context, v, _) => SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _RingPainter(v, stroke, color, track),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v, this.stroke, this.color, this.track);
  final double v, stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final r = (size.shortestSide - stroke) / 2;
    final center = size.center(Offset.zero);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, r, p..color = track);
    if (v > 0) {
      canvas.drawArc(Rect.fromCircle(center: center, radius: r), -math.pi / 2,
          2 * math.pi * v, false, p..color = color);
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.color != color || o.track != track;
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message, this.tile, this.action, this.onAction});

  final IconData icon;
  final String message;
  final Color? tile;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      color: tile ?? c.surface,
      bordered: tile == null,
      radius: Radii.tile,
      child: Column(
        children: [
          Icon(icon, size: 32, color: c.ink.withValues(alpha: 0.7)),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center, style: PlannerText.body.copyWith(color: c.muted)),
          if (action != null) ...[
            const SizedBox(height: 6),
            TextButton(onPressed: onAction, child: Text(action!)),
          ],
        ],
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.color, this.sub, this.onTap, this.icon});

  final IconData? icon;

  final String label;
  final String value;
  final String? sub;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AppCard(
      color: color,
      bordered: color == null,
      radius: Radii.tile,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      onTap: onTap,
      semanticLabel: '$label: $value${sub == null ? '' : ', $sub'}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.surface.withValues(alpha: 0.75),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: c.ink),
              ),
              const SizedBox(height: 10),
            ],
            Text(label, style: PlannerText.label.copyWith(color: c.ink.withValues(alpha: 0.72))),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: PlannerText.numberLarge.copyWith(color: c.ink)),
            ),
            if (sub != null) ...[
              const SizedBox(height: 2),
              Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: PlannerText.caption.copyWith(color: c.ink.withValues(alpha: 0.72))),
            ],
          ],
        ),
      ),
    );
  }
}

/// Category glyph on its soft tile.
class CategoryGlyph extends StatelessWidget {
  const CategoryGlyph(this.category, {super.key, this.size = 40});
  final ExpenseCategory category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: categoryTile(c, category), borderRadius: BorderRadius.circular(size * 0.35)),
      child: Icon(categoryIcon(category), size: size * 0.5, color: c.ink),
    );
  }
}

IconData categoryIcon(ExpenseCategory c) => switch (c) {
      ExpenseCategory.food => Icons.restaurant_rounded,
      ExpenseCategory.transport => Icons.directions_bus_rounded,
      ExpenseCategory.college => Icons.school_rounded,
      ExpenseCategory.books => Icons.menu_book_rounded,
      ExpenseCategory.snacks => Icons.local_cafe_rounded,
      ExpenseCategory.other => Icons.category_rounded,
    };

Color categoryTile(PlannerPalette c, ExpenseCategory cat) => switch (cat) {
      ExpenseCategory.food || ExpenseCategory.snacks => c.tileOrange,
      ExpenseCategory.transport || ExpenseCategory.college => c.tileBlue,
      ExpenseCategory.books || ExpenseCategory.other => c.tileGreen,
    };

Color categoryColor(PlannerPalette c, ExpenseCategory cat) => switch (cat) {
      ExpenseCategory.food => c.accent,
      ExpenseCategory.transport => c.categoryTransport,
      ExpenseCategory.college => c.ink.withValues(alpha: 0.55),
      ExpenseCategory.books => c.positive,
      ExpenseCategory.snacks => const Color(0xFFE0A100),
      ExpenseCategory.other => c.muted,
    };

/// Snackbar that floats above the glass nav when [aboveNav] is true.
void showAppSnackBar(BuildContext context, String message,
    {String? actionLabel, VoidCallback? onAction, bool aboveNav = true}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(message),
    duration: const Duration(seconds: 5),
    margin: EdgeInsets.fromLTRB(16, 0, 16, aboveNav ? 66 + 16 + 12 : 12),
    action: actionLabel == null
        ? null
        : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
  ));
}

/// Asks the user to type [word] before a destructive action.
Future<bool> confirmTyped(BuildContext context,
    {required String title, required String message, String word = 'delete', String confirm = 'Delete'}) async {
  final controller = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: InputDecoration(hintText: 'Type "$word" to confirm'),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              style: TextButton.styleFrom(foregroundColor: context.colors.ink),
              child: const Text('Cancel')),
          TextButton(
            onPressed: controller.text.trim().toLowerCase() == word
                ? () => Navigator.pop(context, true)
                : null,
            style: TextButton.styleFrom(foregroundColor: context.colors.danger),
            child: Text(confirm),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return ok ?? false;
}

Future<bool> confirmSimple(BuildContext context,
    {required String title, required String message, String confirm = 'Delete'}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(foregroundColor: context.colors.ink),
            child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: context.colors.danger),
            child: Text(confirm)),
      ],
    ),
  );
  return ok ?? false;
}

/// Full-width primary button pinned to the bottom of editors, above the keyboard.
class BottomActionBar extends StatelessWidget {
  const BottomActionBar({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(Space.screen, 8, Space.screen, 12),
      child: FilledButton(onPressed: onPressed, child: Text(label)),
    );
  }
}

/// Focuses [node] once the current route has finished animating in, so the
/// keyboard doesn't open (and relayout the page) mid-transition.
void focusAfterRouteTransition(State state, FocusNode node) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!state.mounted) return;
    final anim = ModalRoute.of(state.context)?.animation;
    if (anim == null || anim.isCompleted) {
      node.requestFocus();
      return;
    }
    void listener(AnimationStatus s) {
      if (s != AnimationStatus.completed) return;
      anim.removeStatusListener(listener);
      if (state.mounted) node.requestFocus();
    }

    anim.addStatusListener(listener);
  });
}
