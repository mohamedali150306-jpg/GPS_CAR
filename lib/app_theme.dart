import 'package:flutter/material.dart';

class AppTheme {
  // Graphite / amber palette (names kept so no other file needs to change).
  static const Color bgPrimary   = Color(0xFF0E0F12);
  static const Color bgCard      = Color(0xFF17181D);
  static const Color bgDeep      = Color(0xFF111216);
  static const Color borderColor = Color(0xFF2C2E36);
  static const Color borderBlue  = Color(0xFF6B4416);

  static const Color textPrimary = Color(0xFFF5F2EC);
  static const Color textMuted   = Color(0xFFA8A398);
  static const Color textDim     = Color(0xFF7C786E);

  static const Color blue        = Color(0xFFF47B20);
  static const Color blueLight   = Color(0xFFFFB866);
  static const Color blueDark    = Color(0xFFC45F0A);
  static const Color bgBlue      = Color(0xFF2A1E10);
  static const Color bgBlueDark  = Color(0xFF3B2A14);
  static const Color cyan        = Color(0xFF2EE6C5);

  static const Color green       = Color(0xFF3DDC84);
  static const Color greenBg     = Color(0xFF0F2E1F);
  static const Color greenBorder = Color(0xFF1E7A4A);
  static const Color red         = Color(0xFFFF3B55);
  static const Color redBg       = Color(0xFF3A1422);
  static const Color redBorder   = Color(0xFF9F1C38);
  static const Color yellow      = Color(0xFFFFC857);
  static const Color skyBlue     = Color(0xFF7BD3EA);

  static ThemeData get theme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: bgPrimary,
    colorScheme: const ColorScheme.dark(
      surface: bgPrimary,
      primary: blue,
      secondary: blueLight,
      error: red,
    ),
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: bgCard,
      foregroundColor: textPrimary,
      elevation: 0,
    ),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(color: textPrimary),
      bodySmall: TextStyle(color: textMuted),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF3A2F1E),
      contentTextStyle: const TextStyle(color: textPrimary),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}
