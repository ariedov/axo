import 'package:material_ui/material_ui.dart';

/// Axolotl palette shared with the kid app's vibe.
class AxoColors {
  static const pink = Color(0xFFF9AFBB);
  static const pinkDark = Color(0xFFD96F87);
  static const blush = Color(0xFFFFE3E8);
  static const ink = Color(0xFF3D2C2E);
  static const muted = Color(0xFF8A7376);
  static const cream = Color(0xFFFFF6F4);
  static const card = Color(0xFFFFFCFB);
  static const mint = Color(0xFFBFE8DF);
  static const mintDark = Color(0xFF3C8F81);
  static const gold = Color(0xFFFFD9A0);
}

ThemeData buildAxoTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AxoColors.pink,
    primary: AxoColors.pinkDark,
    onPrimary: Colors.white,
    secondary: AxoColors.mintDark,
    onSecondary: Colors.white,
    surface: AxoColors.card,
    onSurface: AxoColors.ink,
    surfaceContainerHighest: AxoColors.blush,
  );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AxoColors.cream,
    fontFamily: 'Nunito',
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: AxoColors.ink,
      displayColor: AxoColors.ink,
      fontFamily: 'Nunito',
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AxoColors.cream,
      foregroundColor: AxoColors.ink,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Nunito',
        fontSize: 22,
        fontWeight: FontWeight.w800,
        color: AxoColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: AxoColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AxoColors.blush, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AxoColors.pinkDark,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(
          fontFamily: 'Nunito',
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AxoColors.ink,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: AxoColors.pink, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(
          fontFamily: 'Nunito',
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AxoColors.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AxoColors.pink),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AxoColors.blush, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AxoColors.pinkDark, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AxoColors.ink,
      contentTextStyle: const TextStyle(
        fontFamily: 'Nunito',
        color: Colors.white,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AxoColors.card,
      selectedColor: AxoColors.pink,
      labelStyle: const TextStyle(
        fontFamily: 'Nunito',
        fontWeight: FontWeight.w600,
        color: AxoColors.ink,
      ),
      side: const BorderSide(color: AxoColors.blush, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AxoColors.card,
      showDragHandle: true,
    ),
    dividerTheme: const DividerThemeData(color: AxoColors.blush),
  );
}
