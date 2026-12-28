import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/features/home_widgets/services/home_widget_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Constrói o tema claro do Kuanto 3.0 (restringindo customização apenas ao accent).
ThemeData buildLightTheme(Color seedColor) =>
    KuantoThemeData.light(accent: seedColor);

/// Constrói o tema escuro Deep Slate do Kuanto 3.0 (restringindo customização apenas ao accent).
ThemeData buildDarkTheme(Color seedColor) =>
    KuantoThemeData.dark(accent: seedColor);

/// Persists and exposes the selected theme mode (`system`, `light`, `dark`).
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  // Nova cara: escuro azul e o padrao; migracao unica na atualizacao.
  ThemeModeNotifier() : super(ThemeMode.dark) {
    _load();
  }

  static const _prefsKey = 'theme_mode';
  static const _migrationKey = 'kuanto_nova_cara_mode_v1';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_migrationKey) != true) {
        await prefs.setBool(_migrationKey, true);
        await prefs.setString(_prefsKey, ThemeMode.dark.name);
        state = ThemeMode.dark;
        return;
      }
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return;
      state = switch (raw) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    HomeWidgetService.instance.scheduleSync(themeMode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, mode.name);
    } catch (_) {}
  }
}

/// Theme mode provider
final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(),
);

/// Default themes (Mint oficial Kuanto 3.0) kept for callers that do not customize colors.
ThemeData get lightTheme => KuantoThemeData.light();
ThemeData get darkTheme => KuantoThemeData.dark();

/// Cores disponíveis para customização do accent (Mint oficial em primeiro lugar).
const List<Color> kThemeSeedColors = [
  Color(0xFF38BDF8), // Azul (nova cara, oficial)
  Color(0xFF0C8577), // Menta (Kuanto 3.0)
  Color(0xFF7C3AED), // Violeta
  Color(0xFFF97316), // Laranja
  Color(0xFFDB2777), // Rosa
  Color(0xFF0D9488), // Teal
  Color(0xFF4F46E5), // Índigo
  Color(0xFF78716C), // Pedra
];

/// Persists the chosen accent color for the app theme.
class ThemeColorNotifier extends StateNotifier<Color> {
  // Azul da nova cara como cor padrao.
  ThemeColorNotifier() : super(const Color(0xFF38BDF8)) {
    _load();
  }

  static const _prefsKey = 'theme_primary_color';
  static const _migrationKey = 'kuanto_nova_cara_color_v1';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_migrationKey) != true) {
        await prefs.setBool(_migrationKey, true);
        await prefs.setInt(_prefsKey, 0xFF38BDF8);
        state = const Color(0xFF38BDF8);
        return;
      }
      final value = prefs.getInt(_prefsKey);
      if (value != null) state = Color(value);
    } catch (_) {}
  }

  Future<void> setColor(Color color) async {
    state = color;
    HomeWidgetService.instance.scheduleSync(primaryColor: color);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_prefsKey, color.value);
    } catch (_) {}
  }
}

final themeColorProvider = StateNotifierProvider<ThemeColorNotifier, Color>(
  (ref) => ThemeColorNotifier(),
);
