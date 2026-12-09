import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/features/home_widgets/services/home_widget_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Paleta legada mantida temporariamente como ponte de compatibilidade
/// durante a migração incremental para `context.kuanto.colors` (Kuanto 3.0).
class AppColors {
  static const Color primary = Color(0xFF0C8577); // Mint oficial Kuanto 3.0
  static const Color primaryVariant = Color(0xFF0B5C52);
  static const Color secondary = Color(0xFF15803D);
  static const Color secondaryVariant = Color(0xFF064E3B);
  static const Color tertiary = Color(0xFF7C3AED); // Couple Violet
  static const Color tertiaryVariant = Color(0xFF5B21B6);

  // Semantic colors
  static const Color income = Color(0xFF15803D);
  static const Color expense = Color(0xFFDC2626);
  static const Color warning = Color(0xFFB45309);
  static const Color info = Color(0xFF0369A1);

  // Category colors
  static const List<Color> categoryColors = [
    Color(0xFFE11D48), // Alimentação
    Color(0xFF0369A1), // Transporte
    Color(0xFF7C3AED), // Compras
    Color(0xFFB45309), // Lazer
    Color(0xFF059669), // Saúde
    Color(0xFF4F46E5), // Educação
    Color(0xFFDC2626), // Contas
    Color(0xFFDB2777), // Moradia
    Color(0xFF047857), // Investimento
    Color(0xFF475569), // Outros
  ];
}

/// Tokens legados v2 mapeados para o Kuanto 3.0.
abstract final class KuantoColors {
  static const Color mint = KuantoColorTokens.defaultDarkMint;
  static const Color deepBlue = Color(0xFF0B1A2B);

  static const Color background = Color(0xFFF8FAFC);
  static const Color surface = Color(0xFFFFFFFF);

  static const Color darkBackground = Color(0xFF0A1220);
  static const Color darkSurface = Color(0xFF111928);
}

/// Constrói o tema claro do Kuanto 3.0 (restringindo customização apenas ao accent).
ThemeData buildLightTheme(Color seedColor) =>
    KuantoThemeData.light(accent: seedColor);

/// Constrói o tema escuro Deep Slate do Kuanto 3.0 (restringindo customização apenas ao accent).
ThemeData buildDarkTheme(Color seedColor) =>
    KuantoThemeData.dark(accent: seedColor);

/// Persists and exposes the selected theme mode (`system`, `light`, `dark`).
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier() : super(ThemeMode.system) {
    _load();
  }

  static const _prefsKey = 'theme_mode';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
  Color(0xFF0C8577), // Menta (Oficial Kuanto 3.0)
  Color(0xFF2563EB), // Azul
  Color(0xFF7C3AED), // Violeta
  Color(0xFFF97316), // Laranja
  Color(0xFFDB2777), // Rosa
  Color(0xFF0D9488), // Teal
  Color(0xFF4F46E5), // Índigo
  Color(0xFF78716C), // Pedra
];

/// Persists the chosen accent color for the app theme.
class ThemeColorNotifier extends StateNotifier<Color> {
  ThemeColorNotifier() : super(KuantoColorTokens.defaultLightMint) {
    _load();
  }

  static const _prefsKey = 'theme_primary_color';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
