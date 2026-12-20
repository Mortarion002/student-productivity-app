import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/app_theme.dart';
import '../core/theme/tokens.dart';

class GlassTab {
  const GlassTab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// Frosted glass material shared by the bar and the round button.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child, this.radius = Radii.glass});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final br = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: br,
        boxShadow: [
          BoxShadow(color: c.glassShadow, blurRadius: 24, offset: const Offset(0, 8)),
          BoxShadow(color: c.glassShadow.withValues(alpha: c.glassShadow.a * 0.5), blurRadius: 2, offset: const Offset(0, 1)),
        ],
      ),
      child: ClipRRect(
        borderRadius: br,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.glassTint,
                    borderRadius: br,
                    border: Border.all(color: c.glassOutline),
                  ),
                ),
              ),
              // Lit-from-above top edge.
              Positioned(
                top: 0.5,
                left: radius * 0.5,
                right: radius * 0.5,
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [
                      c.glassHighlight.withValues(alpha: 0),
                      c.glassHighlight,
                      c.glassHighlight.withValues(alpha: 0),
                    ]),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.tabs,
    required this.currentIndex,
    required this.onSelect,
  });

  final List<GlassTab> tabs;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mq = MediaQuery.of(context);
    final iconOnly = mq.size.width < 360 || mq.textScaler.scale(12) > 18;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Main navigation',
      child: SizedBox(
        height: 66,
        child: GlassSurface(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: LayoutBuilder(builder: (context, box) {
              final w = box.maxWidth / tabs.length;
              return Stack(
                children: [
                  AnimatedPositioned(
                    duration: context.motion(Motion.slow),
                    // Approximates the navSpring token (damping 0.78): a small overshoot.
                    curve: Curves.easeOutBack,
                    left: w * currentIndex,
                    top: 0,
                    width: w,
                    height: 50,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c.navIndicator,
                        borderRadius: BorderRadius.circular(25),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        Expanded(
                          child: _TabButton(
                            tab: tabs[i],
                            selected: i == currentIndex,
                            iconOnly: iconOnly,
                            index: i,
                            count: tabs.length,
                            onTap: () => onSelect(i),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.iconOnly,
    required this.onTap,
    required this.index,
    required this.count,
  });

  final GlassTab tab;
  final bool selected;
  final bool iconOnly;
  final VoidCallback onTap;
  final int index;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = selected ? c.navIndicatorInk : c.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: '${tab.label}, tab ${index + 1} of $count',
      excludeSemantics: true,
      child: InkResponse(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        radius: 32,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(25),
        child: SizedBox(
          height: 50,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? tab.selectedIcon : tab.icon, size: 24, color: color),
              if (!iconOnly)
                Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  textScaler: TextScaler.noScaling,
                  style: PlannerText.label.copyWith(
                      color: color, fontSize: 11.5, height: 1.25,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 66 dp round glass button with an accent disc and a plus icon.
class GlassActionButton extends StatelessWidget {
  const GlassActionButton({super.key, required this.label, required this.onTap, this.onLongPress});

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onLongPressHint: onLongPress == null ? null : 'More options',
      child: SizedBox.square(
        dimension: 66,
        child: GlassSurface(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                HapticFeedback.lightImpact();
                onTap();
              },
              onLongPress: onLongPress == null
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      onLongPress!();
                    },
              child: Center(
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                  child: Icon(Icons.add_rounded, size: 28, color: c.onAccent),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
