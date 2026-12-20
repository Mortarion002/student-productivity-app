import 'dart:math' as math;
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

const _snap = Cubic(.3, 0, .2, 1);
const _spring = Cubic(.34, 1.56, .64, 1);
const _boing = Cubic(.34, 1.8, .64, 1);

/// Paints the sticker shadows *outside* the glass shape only, so the
/// translucent glass never darkens from a shadow painted underneath it.
class _StickerShadowPainter extends CustomPainter {
  _StickerShadowPainter({required this.radius, required this.hard, required this.soft});
  final double radius;
  final Color hard, soft;

  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.save();
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(-60, -60, size.width + 120, size.height + 120))
      ..addRRect(rr);
    canvas.clipPath(outside);
    if (soft.a > 0) {
      canvas.drawRRect(rr.shift(const Offset(0, 14)),
          Paint()
            ..color = soft
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    }
    if (hard.a > 0) canvas.drawRRect(rr.shift(const Offset(0, 3)), Paint()..color = hard);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StickerShadowPainter o) => o.hard != hard || o.soft != soft || o.radius != radius;
}

/// Frosted, sticker-outlined glass used by the bar and the round button.
class GlassSurface extends StatelessWidget {
  const GlassSurface({super.key, required this.child, this.radius = Radii.glass});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final br = BorderRadius.circular(radius);
    return CustomPaint(
      painter: _StickerShadowPainter(radius: radius, hard: c.glassHardShadow, soft: c.glassShadow),
      child: ClipRRect(
        borderRadius: br,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.glassTint,
              borderRadius: br,
              border: Border.all(color: c.sticker, width: 1.5),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [c.glassHighlight.withValues(alpha: c.glassHighlight.a * 0.35), c.glassTint, c.glassTint],
                stops: const [0, 0.35, 1],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Bubble geometry inside the bar.
class _G {
  const _G(this.x, this.w, this.top, this.h);
  final double x, w, top, h;
}

/// Floating glass tab bar. The lime bubble stretches across from the old tab
/// to the new one, then springs onto it; the new icon pops.
class GlassNavBar extends StatefulWidget {
  const GlassNavBar({super.key, required this.tabs, required this.currentIndex, required this.onSelect});

  final List<GlassTab> tabs;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  State<GlassNavBar> createState() => _GlassNavBarState();
}

class _GlassNavBarState extends State<GlassNavBar> with TickerProviderStateMixin {
  static const _pad = 7.0, _h = 50.0;
  late final _move = AnimationController(vsync: this);
  late final List<AnimationController> _pops =
      List.generate(widget.tabs.length, (_) => AnimationController(vsync: this, duration: const Duration(milliseconds: 460)));
  double _tabW = 70;
  _G? _from, _to;
  bool _stretch = false;
  bool _reduce = false;

  _G _target(int i) => _G(i * _tabW, _tabW, 0, _h);

  _G get _now {
    final f = _from, t = _to;
    if (f == null || t == null) return _target(widget.currentIndex);
    final v = _move.value;
    double l(double a, double b, Curve c, [double end = 1]) => lerpDouble(a, b, c.transform(math.min(v / end, 1)))!;
    if (_stretch) return _G(l(f.x, t.x, _snap), l(f.w, t.w, _snap), l(f.top, t.top, Curves.ease), l(f.h, t.h, Curves.ease));
    return _G(l(f.x, t.x, _spring), l(f.w, t.w, _spring), l(f.top, t.top, _boing, 5 / 6), l(f.h, t.h, _boing, 5 / 6));
  }

  void _settle(int i) {
    _from = _now;
    _to = _target(i);
    _stretch = false;
    _move.duration = const Duration(milliseconds: 520);
    _move.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _move.addStatusListener((s) {
      if (s == AnimationStatus.completed && _stretch) _settle(widget.currentIndex);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(GlassNavBar old) {
    super.didUpdateWidget(old);
    final a = old.currentIndex, b = widget.currentIndex;
    if (a == b) return;
    if (_reduce) {
      _move.stop();
      _from = _to = null;
      return;
    }
    _pops[b].forward(from: 0);
    // Stretch across both tabs (thinner) for 170 ms, then spring onto the new one.
    final lo = math.min(a, b), hi = math.max(a, b);
    _from = _now;
    _to = _G(lo * _tabW, (hi - lo + 1) * _tabW, 5, _h - 10);
    _stretch = true;
    _move.duration = const Duration(milliseconds: 170);
    _move.forward(from: 0);
  }

  @override
  void dispose() {
    _move.dispose();
    for (final p in _pops) {
      p.dispose();
    }
    super.dispose();
  }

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
            padding: const EdgeInsets.all(_pad),
            child: LayoutBuilder(builder: (context, box) {
              _tabW = box.maxWidth / widget.tabs.length;
              return Stack(
                children: [
                  RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _move,
                      builder: (context, _) {
                        final g = _now;
                        return Stack(children: [
                          Positioned(
                            key: const Key('nav-bubble'),
                            left: g.x,
                            top: g.top - 1.5,
                            width: g.w,
                            height: g.h - 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: c.lime,
                                borderRadius: BorderRadius.circular(g.h / 2),
                                border: Border.all(color: const Color(0xFF141414), width: 1.5),
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Color.lerp(c.lime, Colors.white, 0.35)!, c.lime, c.lime],
                                  stops: const [0, 0.45, 1],
                                ),
                              ),
                            ),
                          ),
                        ]);
                      },
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < widget.tabs.length; i++)
                        Expanded(child: _tab(i, iconOnly)),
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

  Widget _tab(int i, bool iconOnly) {
    final c = context.colors;
    final on = i == widget.currentIndex;
    final tab = widget.tabs[i];
    final color = on ? const Color(0xFF141414) : c.muted;
    return Semantics(
      button: true,
      selected: on,
      label: '${tab.label}, tab ${i + 1} of ${widget.tabs.length}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onSelect(i);
        },
        child: SizedBox(
          height: _h,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedBuilder(
                animation: _pops[i],
                builder: (context, child) {
                  final t = _pops[i].value;
                  final k = t == 0 || t == 1
                      ? 0.0
                      : t < .5
                          ? _spring.transform(t * 2)
                          : 1 - _spring.transform((t - .5) * 2);
                  return Transform.translate(
                    offset: Offset(0, -2.5 * k),
                    child: Transform.scale(scale: 1 + .18 * k, child: child),
                  );
                },
                child: Icon(on ? tab.selectedIcon : tab.icon, size: 23, color: color),
              ),
              if (!iconOnly)
                Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  textScaler: TextScaler.noScaling,
                  style: PlannerText.label.copyWith(
                      color: color, fontSize: 11.5, height: 1.25, fontWeight: on ? FontWeight.w700 : FontWeight.w500),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 66 dp round glass button with an orange sticker disc and a plus icon.
class GlassActionButton extends StatefulWidget {
  const GlassActionButton({super.key, required this.label, required this.onTap, this.onLongPress});

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<GlassActionButton> createState() => _GlassActionButtonState();
}

class _GlassActionButtonState extends State<GlassActionButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      onLongPressHint: widget.onLongPress == null ? null : 'More options',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                setState(() => _down = false);
                HapticFeedback.mediumImpact();
                widget.onLongPress!();
              },
        child: SizedBox.square(
          dimension: 66,
          child: GlassSurface(
            child: Center(
              child: AnimatedScale(
                scale: _down ? 0.88 : 1,
                duration: context.motion(Motion.fast),
                curve: Curves.easeOut,
                child: Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: c.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF141414), width: 1.5),
                  ),
                  child: const Icon(Icons.add_rounded, size: 28, color: Color(0xFF141414)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
