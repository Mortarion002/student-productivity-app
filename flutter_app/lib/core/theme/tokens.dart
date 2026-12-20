import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Colour, type, shape and motion tokens from docs/DESIGN.md §3.
class PlannerPalette {
  const PlannerPalette({
    required this.bg,
    required this.surface,
    required this.border,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.accentInk,
    required this.positive,
    required this.positiveContainer,
    required this.onPositiveContainer,
    required this.danger,
    required this.dangerContainer,
    required this.tileOrange,
    required this.tileBlue,
    required this.tileGreen,
    required this.hero,
    required this.heroBorder,
    required this.onHero,
    required this.onHeroMuted,
    required this.scrim,
    required this.glassTint,
    required this.glassFallback,
    required this.glassOutline,
    required this.glassHighlight,
    required this.glassShadow,
    required this.navIndicator,
    required this.navIndicatorInk,
    required this.track,
    required this.categoryTransport,
    required this.lime,
    required this.sticker,
    required this.tileLemon,
    required this.tileLilac,
    required this.glassHardShadow,
  });

  /// Playful accent for the active nav pill and selected chips.
  final Color lime;

  /// Outline colour for sticker-style chrome (nav, chips, + button).
  final Color sticker;
  final Color tileLemon;
  final Color tileLilac;

  /// The 3 dp offset "sticker" shadow under the nav (transparent in dark mode).
  final Color glassHardShadow;

  /// Pastel card colours, cycled for notes and stat tiles.
  List<Color> get pastels => [tileOrange, tileBlue, tileGreen, tileLemon, tileLilac];

  final Color bg;
  final Color surface;
  final Color border;
  final Color ink;
  final Color muted;
  final Color accent;
  final Color onAccent;
  final Color accentInk;
  final Color positive;
  final Color positiveContainer;
  final Color onPositiveContainer;
  final Color danger;
  final Color dangerContainer;
  final Color tileOrange;
  final Color tileBlue;
  final Color tileGreen;
  final Color hero;
  final Color heroBorder;
  final Color onHero;
  final Color onHeroMuted;
  final Color scrim;
  final Color glassTint;
  final Color glassFallback;
  final Color glassOutline;
  final Color glassHighlight;
  final Color glassShadow;
  final Color navIndicator;
  final Color navIndicatorInk;
  final Color track;
  final Color categoryTransport;

  static const light = PlannerPalette(
    bg: Color(0xFFF4F4F2),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFE6E6E3),
    ink: Color(0xFF14182B),
    muted: Color(0xFF5E6372),
    accent: Color(0xFFF2641E),
    onAccent: Color(0xFF14182B),
    accentInk: Color(0xFFB8440C),
    positive: Color(0xFF1E8E5A),
    positiveContainer: Color(0xFFE6F4EC),
    onPositiveContainer: Color(0xFF17724A),
    danger: Color(0xFFC62F2F),
    dangerContainer: Color(0xFFFBE7E5),
    tileOrange: Color(0xFFFFE3D3),
    tileBlue: Color(0xFFDCEEF9),
    tileGreen: Color(0xFFE3F3E8),
    hero: Color(0xFF14182B),
    heroBorder: Color(0x00000000),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFB9BCC8),
    scrim: Color(0x6614182B),
    glassTint: Color(0xB8FFFFFF),
    glassFallback: Color(0xEBFFFFFF),
    glassOutline: Color(0xB3FFFFFF),
    glassHighlight: Color(0xE6FFFFFF),
    glassShadow: Color(0x2E000000),
    navIndicator: Color(0x24F2641E),
    navIndicatorInk: Color(0xFFB8440C),
    track: Color(0xFFEEEEEB),
    categoryTransport: Color(0xFF3A8FD0),
    lime: Color(0xFF8CE36E),
    sticker: Color(0xFF141414),
    tileLemon: Color(0xFFFFF1BF),
    tileLilac: Color(0xFFE9E1FF),
    glassHardShadow: Color(0xFF141414),
  );

  static const dark = PlannerPalette(
    bg: Color(0xFF0F1110),
    surface: Color(0xFF1A1D1B),
    border: Color(0xFF2A2E2B),
    ink: Color(0xFFF2F3EF),
    muted: Color(0xFFA3A8A4),
    accent: Color(0xFFFF7433),
    onAccent: Color(0xFF14182B),
    accentInk: Color(0xFFFF9A66),
    positive: Color(0xFF4CC38A),
    positiveContainer: Color(0xFF16301F),
    onPositiveContainer: Color(0xFF8EE0B4),
    danger: Color(0xFFFF7B72),
    dangerContainer: Color(0xFF3A1C1A),
    tileOrange: Color(0xFF3A2418),
    tileBlue: Color(0xFF17293A),
    tileGreen: Color(0xFF18301F),
    hero: Color(0xFF232838),
    heroBorder: Color(0xFF2F3446),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFB9BCC8),
    scrim: Color(0x8C000000),
    glassTint: Color(0xD11C1F1C),
    glassFallback: Color(0xF21C1F1C),
    glassOutline: Color(0x14FFFFFF),
    glassHighlight: Color(0x1AFFFFFF),
    glassShadow: Color(0x66000000),
    navIndicator: Color(0x1FFFFFFF),
    navIndicatorInk: Color(0xFFF2F3EF),
    track: Color(0xFF2A2E2B),
    categoryTransport: Color(0xFF6BB4EC),
    lime: Color(0xFF8CE36E),
    sticker: Color(0x29FFFFFF),
    tileLemon: Color(0xFF3A3418),
    tileLilac: Color(0xFF2A2540),
    glassHardShadow: Color(0x00000000),
  );
}

class Radii {
  static const card = 24.0;
  static const tile = 20.0;
  static const input = 16.0;
  static const thumb = 14.0;
  static const glass = 33.0;
}

class Space {
  static const screen = 20.0;
  static const gap = 12.0;
  static const card = 20.0;

  /// Bottom padding so list content scrolls clear of the floating glass nav.
  static double navClearance(double bottomInset) => 66 + 16 + bottomInset + 16;
}

class Motion {
  static const fast = Duration(milliseconds: 120);
  static const standard = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 320);
  static const standardCurve = Cubic(0.2, 0, 0, 1);
  static const decelerate = Cubic(0.05, 0.7, 0.1, 1);
}

const kFontFamily = 'PlusJakartaSans';
const kTabular = [FontFeature.tabularFigures()];
