import 'package:flutter/material.dart';
import 'package:kuanto_app/core/design_system/tokens/kuanto_colors.dart';
import 'package:kuanto_app/core/design_system/tokens/kuanto_spacing.dart';
import 'package:kuanto_app/core/design_system/tokens/kuanto_typography.dart';

/// Extensão única de tema do Design System Kuanto 3.0.
///
/// Todos os componentes leem `context.kuanto` em vez de cores hardcoded.
@immutable
class KuantoTheme extends ThemeExtension<KuantoTheme> {
  const KuantoTheme({
    required this.brightness,
    required this.colors,
    required this.typography,
    required this.spacing,
    required this.radius,
    required this.elevation,
  });

  factory KuantoTheme.light({Color? accent}) {
    final colors = KuantoColorTokens.light(accent: accent);
    return KuantoTheme(
      brightness: Brightness.light,
      colors: colors,
      typography: KuantoTypography.fromColors(
        primaryText: colors.textPrimary,
        secondaryText: colors.textSecondary,
      ),
      spacing: const KuantoSpacing(),
      radius: const KuantoRadius(),
      elevation: KuantoElevation.light(),
    );
  }

  factory KuantoTheme.dark({Color? accent}) {
    final colors = KuantoColorTokens.dark(accent: accent);
    return KuantoTheme(
      brightness: Brightness.dark,
      colors: colors,
      typography: KuantoTypography.fromColors(
        primaryText: colors.textPrimary,
        secondaryText: colors.textSecondary,
      ),
      spacing: const KuantoSpacing(),
      radius: const KuantoRadius(),
      elevation: KuantoElevation.dark(),
    );
  }

  final Brightness brightness;
  final KuantoColorTokens colors;
  final KuantoTypography typography;
  final KuantoSpacing spacing;
  final KuantoRadius radius;
  final KuantoElevation elevation;

  bool get isDark => brightness == Brightness.dark;

  @override
  KuantoTheme copyWith({
    Brightness? brightness,
    KuantoColorTokens? colors,
    KuantoTypography? typography,
    KuantoSpacing? spacing,
    KuantoRadius? radius,
    KuantoElevation? elevation,
  }) {
    return KuantoTheme(
      brightness: brightness ?? this.brightness,
      colors: colors ?? this.colors,
      typography: typography ?? this.typography,
      spacing: spacing ?? this.spacing,
      radius: radius ?? this.radius,
      elevation: elevation ?? this.elevation,
    );
  }

  @override
  KuantoTheme lerp(covariant ThemeExtension<KuantoTheme>? other, double t) {
    if (other is! KuantoTheme) return this;
    return KuantoTheme(
      brightness: t < 0.5 ? brightness : other.brightness,
      colors: KuantoColorTokens.lerp(colors, other.colors, t),
      typography: KuantoTypography.lerp(typography, other.typography, t),
      spacing: t < 0.5 ? spacing : other.spacing,
      radius: t < 0.5 ? radius : other.radius,
      elevation: KuantoElevation.lerp(elevation, other.elevation, t),
    );
  }
}

/// Acesso ergonômico ao Design System Kuanto 3.0 a partir de qualquer [BuildContext].
extension KuantoThemeContext on BuildContext {
  KuantoTheme get kuanto {
    final ext = Theme.of(this).extension<KuantoTheme>();
    if (ext != null) return ext;
    return Theme.of(this).brightness == Brightness.dark
        ? KuantoTheme.dark()
        : KuantoTheme.light();
  }
}

/// Construtores de [ThemeData] Material 3 completos do Kuanto 3.0.
abstract final class KuantoThemeData {
  static ThemeData light({Color? accent}) {
    final kuanto = KuantoTheme.light(accent: accent);
    return _buildThemeData(kuanto);
  }

  static ThemeData dark({Color? accent}) {
    final kuanto = KuantoTheme.dark(accent: accent);
    return _buildThemeData(kuanto);
  }

  static ThemeData _buildThemeData(KuantoTheme kuanto) {
    final c = kuanto.colors;
    final r = kuanto.radius;
    final t = kuanto.typography;
    final isDark = kuanto.isDark;

    final scheme = ColorScheme.fromSeed(
      seedColor: c.brandPrimary,
      brightness: kuanto.brightness,
    ).copyWith(
      primary: c.brandPrimary,
      onPrimary: c.textOnBrand,
      primaryContainer: c.brandPrimaryContainer,
      onPrimaryContainer: c.brandPrimaryOnContainer,
      secondary: c.brandPrimary,
      onSecondary: c.textOnBrand,
      secondaryContainer: c.surface2,
      onSecondaryContainer: c.textPrimary,
      tertiary: c.coupleAccent,
      onTertiary: isDark ? const Color(0xFF0B1A2B) : Colors.white,
      tertiaryContainer: c.coupleContainer,
      onTertiaryContainer: c.coupleAccent,
      error: c.expense,
      onError: isDark ? const Color(0xFF0B1A2B) : Colors.white,
      errorContainer: c.expenseContainer,
      onErrorContainer: c.expense,
      surface: c.surface1,
      onSurface: c.textPrimary,
      surfaceContainerLowest: c.background,
      surfaceContainerLow: c.surface1,
      surfaceContainer: c.surface2,
      surfaceContainerHigh: c.surface3,
      surfaceContainerHighest: c.surface3,
      onSurfaceVariant: c.textSecondary,
      outline: c.borderStrong,
      outlineVariant: c.borderSubtle,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: kuanto.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      textTheme: t.toTextTheme(),
      extensions: [kuanto],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: c.background,
        foregroundColor: c.textPrimary,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: t.h2.copyWith(
          color: c.textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
      ),
      cardTheme: CardTheme(
        elevation: 0,
        color: c.surface1,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: r.lgBorder,
          side: BorderSide(color: c.borderSubtle),
        ),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surface1,
        selectedColor: c.brandPrimary,
        checkmarkColor: c.textOnBrand,
        side: BorderSide(color: c.borderSubtle),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
        ),
        labelStyle: t.labelMd.copyWith(
          color: c.textSecondary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        secondaryLabelStyle: t.labelMd.copyWith(
          color: c.textOnBrand,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected)
                ? c.brandPrimary
                : c.surface1;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            return states.contains(WidgetState.selected)
                ? c.textOnBrand
                : c.textSecondary;
          }),
          side: WidgetStatePropertyAll(BorderSide(color: c.borderSubtle)),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          textStyle: WidgetStatePropertyAll(
            t.labelLg.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(c.surface1),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        side: WidgetStatePropertyAll(BorderSide(color: c.borderSubtle)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        hintStyle: WidgetStatePropertyAll(
          t.bodyMd.copyWith(color: c.textTertiary),
        ),
        textStyle: WidgetStatePropertyAll(
          t.bodyMd.copyWith(color: c.textPrimary),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface2,
        hintStyle: t.bodyMd.copyWith(color: c.textTertiary),
        labelStyle: t.labelLg.copyWith(color: c.textSecondary),
        border: OutlineInputBorder(
          borderRadius: r.mdBorder,
          borderSide: BorderSide(color: c.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: r.mdBorder,
          borderSide: BorderSide(color: c.borderStrong),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: r.mdBorder,
          borderSide: BorderSide(color: c.borderBrand, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: r.mdBorder,
          borderSide: BorderSide(color: c.expense),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: r.mdBorder,
          borderSide: BorderSide(color: c.expense, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.brandPrimary,
          foregroundColor: c.textOnBrand,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
          elevation: 0,
          textStyle: t.labelLg.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.brandPrimary,
          foregroundColor: c.textOnBrand,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
          textStyle: t.labelLg.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.brandPrimary,
          shape: RoundedRectangleBorder(borderRadius: r.smBorder),
          textStyle: t.labelLg.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
          side: BorderSide(color: c.borderStrong),
          foregroundColor: c.textPrimary,
          textStyle: t.labelLg.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        type: BottomNavigationBarType.fixed,
        selectedItemColor: c.brandPrimary,
        unselectedItemColor: c.textSecondary,
        elevation: 0,
        backgroundColor: c.surface1,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 72,
        elevation: 0,
        backgroundColor: c.surface1,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.brandPrimaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 24,
            color: selected ? c.brandPrimary : c.textSecondary,
          );
        }),
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((states) {
          final selected = states.contains(WidgetState.selected);
          return t.labelMd.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? c.brandPrimary : c.textSecondary,
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.brandPrimary,
        foregroundColor: c.textOnBrand,
        elevation: 2,
        shape: const CircleBorder(),
      ),
      dividerTheme: DividerThemeData(
        color: c.borderSubtle,
        thickness: 1,
        space: 1,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
        textColor: c.textPrimary,
        iconColor: c.textSecondary,
      ),
      dialogTheme: DialogTheme(
        backgroundColor: c.surface1,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: r.xlBorder,
          side: BorderSide(color: c.borderSubtle),
        ),
        titleTextStyle: t.h2.copyWith(
          color: c.textPrimary,
          fontSize: 24,
          fontWeight: FontWeight.w800,
        ),
        contentTextStyle: t.bodyMd.copyWith(color: c.textSecondary),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface1,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(r.xl)),
        ),
        showDragHandle: true,
        dragHandleColor: c.borderStrong,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark ? c.surface3 : c.deepNavy,
        contentTextStyle: t.bodyMd.copyWith(color: Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: r.mdBorder),
      ),
    );
  }
}
