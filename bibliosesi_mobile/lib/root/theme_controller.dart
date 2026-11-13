
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppThemeController {
  static const String _chave = 'tema_escuro';

  // O aplicativo começa no modo claro.
  static final ValueNotifier<ThemeMode> modo =
      ValueNotifier(ThemeMode.light);

  static Future<void> carregar() async {
    final prefs = await SharedPreferences.getInstance();

    // Se nunca escolheu um tema, começa no modo claro.
    final escuro = prefs.getBool(_chave) ?? false;

    modo.value = escuro ? ThemeMode.dark : ThemeMode.light;
  }

  static Future<void> alternar(bool escuro) async {
    modo.value = escuro ? ThemeMode.dark : ThemeMode.light;

    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool(_chave, escuro);
  }
}
