import 'package:flutter/material.dart';

import 'tokens.dart';

/// Extra colours and text styles that Material's [ColorScheme] has no slot for.
@immutable
class PlannerColors extends ThemeExtension<PlannerColors> {
  const PlannerColors(this.p);

  final PlannerPalette p;

  @override
  PlannerColors copyWith({PlannerPalette? p}) => PlannerColors(p ?? this.p);

  @override
  PlannerColors lerp(PlannerColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

class PlannerText {
  static TextStyle _s(double size, double height, FontWeight w,
          {List<FontFeature>? features, double? spacing}) =>
      TextStyle(
        fontFamily: kFontFamily,
        fontSize: size,
        height: height / size,
        fontWeight: w,
        fontFeatures: features,
        letterSpacing: spacing,
      );

  static final displayNumber =
      _s(44, 48, FontWeight.w800, features: kTabular, spacing: -0.5);
  static final numberLarge = _s(28, 34, FontWeight.w800, features: kTabular);
  static final headline = _s(28, 34, FontWeight.w700, spacing: -0.2);
  static final title = _s(20, 26, FontWeight.w700);
  static final titleSmall = _s(16, 22, FontWeight.w600);
  static final body = _s(15, 22, FontWeight.w400);
  static final bodyStrong = _s(15, 22, FontWeight.w600, features: kTabular);
  static final caption = _s(13, 18, FontWeight.w500);
  static final label = _s(12, 16, FontWeight.w600);
  static final overline = _s(12, 16, FontWeight.w700, spacing: 0.6);
}

class PlannerTheme {
  static ThemeData light() => _build(PlannerPalette.light, Brightness.light);
  static ThemeData dark() => _build(PlannerPalette.dark, Brightness.dark);

  static ThemeData _build(PlannerPalette p, Brightness b) {
    final scheme = ColorScheme(
      brightness: b,
      primary: p.ink,
      onPrimary: p.bg,
      secondary: p.accent,
      onSecondary: p.onAccent,
      tertiary: p.positive,
      onTertiary: Colors.white,
      error: p.danger,
      onError: Colors.white,
      surface: p.surface,
      onSurface: p.ink,
      onSurfaceVariant: p.muted,
      outline: p.border,
      outlineVariant: p.border,
      surfaceContainerLowest: p.surface,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.surface,
      surfaceContainerHighest: p.bg,
      inverseSurface: p.ink,
      onInverseSurface: p.bg,
      inversePrimary: p.accent,
      scrim: p.scrim,
      shadow: p.glassShadow,
    );
    final text = TextTheme(
      displayLarge: PlannerText.displayNumber,
      headlineMedium: PlannerText.headline,
      titleLarge: PlannerText.title,
      titleMedium: PlannerText.titleSmall,
      titleSmall: PlannerText.titleSmall,
      bodyLarge: PlannerText.body,
      bodyMedium: PlannerText.body,
      bodySmall: PlannerText.caption,
      labelLarge: PlannerText.titleSmall.copyWith(fontSize: 15),
      labelMedium: PlannerText.label,
      labelSmall: PlannerText.label,
    ).apply(bodyColor: p.ink, displayColor: p.ink);

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Radii.input),
      borderSide: BorderSide(color: p.border),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: b,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      fontFamily: kFontFamily,
      textTheme: text,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      extensions: [PlannerColors(p)],
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: PlannerText.titleSmall.copyWith(
            color: p.ink, fontSize: 17, fontWeight: FontWeight.w700),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.surface,
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: inputBorder.copyWith(
            borderSide: BorderSide(color: p.ink, width: 1.5)),
        errorBorder:
            inputBorder.copyWith(borderSide: BorderSide(color: p.danger)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: PlannerText.body.copyWith(color: p.muted),
        labelStyle: PlannerText.body.copyWith(color: p.muted),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.ink,
          foregroundColor: p.bg,
          disabledBackgroundColor: p.border,
          disabledForegroundColor: p.muted,
          minimumSize: const Size.fromHeight(56),
          shape: const StadiumBorder(),
          textStyle: PlannerText.titleSmall,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.accentInk,
          minimumSize: const Size(48, 48),
          textStyle: PlannerText.titleSmall.copyWith(fontSize: 15),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
            foregroundColor: p.ink, minimumSize: const Size(48, 48)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: p.scrim,
        showDragHandle: true,
        dragHandleColor: p.border,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        barrierColor: p.scrim,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.card)),
        titleTextStyle: PlannerText.title.copyWith(color: p.ink),
        contentTextStyle: PlannerText.body.copyWith(color: p.muted),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: b == Brightness.light ? p.ink : p.surface,
        contentTextStyle: PlannerText.body.copyWith(color: Colors.white),
        actionTextColor: p.accent,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: p.border)),
        textStyle: PlannerText.body.copyWith(color: p.ink),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: p.surface,
        headerForegroundColor: p.ink,
        todayForegroundColor: WidgetStatePropertyAll(p.accentInk),
        todayBorder: BorderSide(color: p.accent),
        dayBackgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.ink : null),
        dayForegroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.bg : p.ink),
        confirmButtonStyle: TextButton.styleFrom(foregroundColor: p.ink),
        cancelButtonStyle: TextButton.styleFrom(foregroundColor: p.muted),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.ink : p.border),
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? p.bg : p.muted),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent),
      textSelectionTheme: TextSelectionThemeData(
          cursorColor: p.accent, selectionHandleColor: p.accent),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );
  }
}

extension PlannerContext on BuildContext {
  PlannerPalette get colors => Theme.of(this).extension<PlannerColors>()!.p;
  bool get reducedMotion => MediaQuery.disableAnimationsOf(this);
  Duration motion(Duration d) => reducedMotion ? Duration.zero : d;
}
