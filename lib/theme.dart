import 'package:flutter/material.dart';

/// 海岛配色：深海蓝 + 珊瑚橙 + 沙色。全应用只有一组 const 颜色，省内存。
class IsleColors {
  static const deep = Color(0xFF0E3B43);
  static const sea = Color(0xFF1B6E75);
  static const coral = Color(0xFFFF7A59);
  static const sand = Color(0xFFF7F3EA);
  static const ink = Color(0xFF1C2B2D);
  static const mint = Color(0xFFCFEAE4);
  static const warn = Color(0xFFB3541E);
  static const ok = Color(0xFF2E7D32);
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: false,
    brightness: Brightness.light,
    scaffoldBackgroundColor: IsleColors.sand,
    colorScheme: const ColorScheme.light(
      primary: IsleColors.sea,
      secondary: IsleColors.coral,
      surface: Colors.white,
      onPrimary: Colors.white,
    ),
    textTheme: const TextTheme(
      displaySmall: TextStyle(
          fontSize: 40, fontWeight: FontWeight.w700, color: IsleColors.ink),
      titleLarge: TextStyle(
          fontSize: 20, fontWeight: FontWeight.w600, color: IsleColors.ink),
      bodyMedium: TextStyle(fontSize: 15, color: IsleColors.ink, height: 1.5),
      bodySmall: TextStyle(fontSize: 13, color: Color(0xFF5B6B6D), height: 1.4),
    ),
  );
  return base.copyWith(
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: IsleColors.sea,
        foregroundColor: Colors.white,
        elevation: 0,
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: IsleColors.sea,
        side: const BorderSide(color: IsleColors.sea, width: 1.2),
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: const TextStyle(color: Color(0xFF8A9A9C), fontSize: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDDE5E4)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFDDE5E4)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: IsleColors.sea, width: 1.6),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: IsleColors.sand,
      elevation: 0,
      centerTitle: false,
      foregroundColor: IsleColors.ink,
      titleTextStyle: TextStyle(
          fontSize: 19, fontWeight: FontWeight.w700, color: IsleColors.ink),
    ),
  );
}
