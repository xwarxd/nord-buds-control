import 'package:flutter/material.dart';

/// Terminal palette: blue-black surfaces, cyan + green phosphor accents.
class Term {
  static const bg = Color(0xFF03060C);
  static const surface = Color(0xFF070D19);
  static const raised = Color(0xFF0B1424);
  static const line = Color(0xFF15223A);
  static const lineHi = Color(0xFF233A60);
  static const text = Color(0xFFD3E0FF);
  static const dim = Color(0xFF6A7DA4);
  static const faint = Color(0xFF384867);
  static const cyan = Color(0xFF35E6FF);
  static const green = Color(0xFF3CFF9B);
  static const amber = Color(0xFFFFC24B);
  static const red = Color(0xFFFF4F6D);
  static const mono = 'monospace';
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Term.cyan, brightness: Brightness.dark).copyWith(
    primary: Term.cyan,
    onPrimary: Term.bg,
    secondary: Term.green,
    onSecondary: Term.bg,
    surface: Term.surface,
    onSurface: Term.text,
    onSurfaceVariant: Term.dim,
    surfaceContainerLowest: Term.bg,
    surfaceContainerLow: Term.surface,
    surfaceContainer: Term.surface,
    surfaceContainerHigh: Term.raised,
    surfaceContainerHighest: Term.raised,
    outline: Term.lineHi,
    outlineVariant: Term.line,
    error: Term.red,
    onError: Term.bg,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: Term.mono,
    scaffoldBackgroundColor: Term.bg,
    splashFactory: InkRipple.splashFactory,
  );
  const shape6 = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6)));
  const btnText = TextStyle(fontFamily: Term.mono, fontWeight: FontWeight.w700, letterSpacing: 1.2);
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide(color: c, width: w));

  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: Term.text, displayColor: Term.text, fontFamily: Term.mono),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Term.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Term.cyan.withValues(alpha: 0.13),
      indicatorShape: shape6,
      height: 66,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontFamily: Term.mono,
            fontSize: 11,
            letterSpacing: 1.5,
            fontWeight: FontWeight.w700,
            color: s.contains(WidgetState.selected) ? Term.cyan : Term.dim,
          )),
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Term.cyan : Term.dim)),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: Term.raised,
      contentTextStyle: TextStyle(fontFamily: Term.mono, color: Term.text, fontSize: 13),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Term.lineHi),
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: Term.surface,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(fontFamily: Term.mono, color: Term.cyan, fontSize: 16, fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Term.lineHi),
        borderRadius: BorderRadius.all(Radius.circular(10)),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Term.surface,
      modalBackgroundColor: Term.surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: Term.faint,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: Term.lineHi),
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Term.bg,
      hintStyle: const TextStyle(color: Term.faint),
      border: border(Term.lineHi),
      enabledBorder: border(Term.lineHi),
      focusedBorder: border(Term.cyan, 1.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Term.cyan,
        foregroundColor: Term.bg,
        disabledBackgroundColor: Term.line,
        disabledForegroundColor: Term.faint,
        textStyle: btnText,
        shape: shape6,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Term.cyan,
        side: const BorderSide(color: Term.lineHi),
        textStyle: btnText.copyWith(fontSize: 12),
        shape: shape6,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Term.cyan, textStyle: btnText.copyWith(fontSize: 12)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Term.cyan, linearTrackColor: Term.line),
    dividerTheme: const DividerThemeData(color: Term.line, thickness: 1, space: 1),
    listTileTheme: const ListTileThemeData(iconColor: Term.cyan, textColor: Term.text),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Term.cyan,
      selectionColor: Term.cyan.withValues(alpha: 0.3),
      selectionHandleColor: Term.cyan,
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(color: Term.raised, border: Border.fromBorderSide(BorderSide(color: Term.lineHi))),
      textStyle: TextStyle(fontFamily: Term.mono, color: Term.text, fontSize: 12),
    ),
  );
}
