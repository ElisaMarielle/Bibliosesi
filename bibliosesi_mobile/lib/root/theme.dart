
import 'package:flutter/material.dart';
import 'pallet.dart';

class AppTheme {
  static ThemeData get darkTheme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,

    scaffoldBackgroundColor: AppPalette.background,
    primaryColor: AppPalette.primary,

    colorScheme: ColorScheme.fromSeed(
      seedColor: AppPalette.primary,
      brightness: Brightness.dark,
      surface: AppPalette.surface,
    ),

    appBarTheme: const AppBarTheme(
      backgroundColor: AppPalette.background,
      foregroundColor: AppPalette.white,
      elevation: 0,
    ),

    cardColor: AppPalette.surface,

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppPalette.surface,

      labelStyle: const TextStyle(
        color: AppPalette.gray,
      ),

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppPalette.gray,
        ),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppPalette.primary,
          width: 2,
        ),
      ),
    ),
  );

  static ThemeData get lightTheme => ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,

    scaffoldBackgroundColor: AppPalette.lightBackground,
    primaryColor: AppPalette.primary,

    colorScheme: ColorScheme.fromSeed(
      seedColor: AppPalette.primary,
      brightness: Brightness.light,
      surface: AppPalette.lightSurface,
    ),

    appBarTheme: const AppBarTheme(
      backgroundColor: AppPalette.primary,
      foregroundColor: AppPalette.white,
      elevation: 0,
    ),

    cardColor: AppPalette.lightSurface,

    textTheme: const TextTheme(
      bodyMedium: TextStyle(
        color: AppPalette.lightText,
      ),
    ),

    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppPalette.lightSurface,

      labelStyle: const TextStyle(
        color: AppPalette.lightGray,
      ),

      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
      ),

      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: Color(0xFFCCCCCC),
        ),
      ),

      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: AppPalette.primary,
          width: 2,
        ),
      ),
    ),
  );
}
