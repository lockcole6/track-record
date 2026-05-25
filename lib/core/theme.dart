import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const _bgColor = Color(0xFF0A0A0F);
const _surfaceColor = Color(0xFF14141C);
const _cardColor = Color(0xFF1C1C28);
const _accentColor = Color(0xFF4FC3F7);
const _accentOrange = Color(0xFFFF6B35);

ThemeData buildTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: _bgColor,
    colorScheme: const ColorScheme.dark(
      surface: _surfaceColor,
      primary: _accentColor,
      secondary: _accentOrange,
      onSurface: Colors.white,
    ),
    cardColor: _cardColor,
    textTheme: GoogleFonts.notoSansJpTextTheme(ThemeData.dark().textTheme),
    appBarTheme: const AppBarTheme(
      backgroundColor: _bgColor,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: _surfaceColor,
      selectedItemColor: _accentColor,
      unselectedItemColor: Color(0xFF5A5A6E),
      type: BottomNavigationBarType.fixed,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: _cardColor,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _accentColor, width: 1.5),
      ),
      labelStyle: const TextStyle(color: Color(0xFF8888AA)),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _accentColor,
        foregroundColor: Colors.black,
        minimumSize: const Size(double.infinity, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
  );
}
