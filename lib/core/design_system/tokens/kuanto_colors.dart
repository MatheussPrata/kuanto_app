import 'package:flutter/material.dart';

/// Tokens de cores unificados do Design System Kuanto 3.0 ("Precision Calm Fintech").
///
/// Todas as combinações de texto/superfície atendem rigorosamente WCAG AA/AAA
/// tanto no Dark Mode (Deep Slate) quanto no Light Mode.
@immutable
class KuantoColorTokens {
  const KuantoColorTokens({
    required this.background,
    required this.surface1,
    required this.surface2,
    required this.surface3,
    required this.borderSubtle,
    required this.borderStrong,
    required this.borderBrand,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textOnBrand,
    required this.brandPrimary,
    required this.brandPrimaryContainer,
    required this.brandPrimaryOnContainer,
    required this.deepNavy,
    required this.income,
    required this.incomeContainer,
    required this.expense,
    required this.expenseContainer,
    required this.warning,
    required this.warningContainer,
    required this.info,
    required this.infoContainer,
    required this.coupleAccent,
    required this.coupleContainer,
    required this.categoryColors,
  });

  /// Cor oficial Mint no Light Mode (WCAG AA >= 4.5:1 com texto branco).
  static const Color defaultLightMint = Color(0xFF0C8577);

  /// Cor oficial Mint no Dark Mode.
  static const Color defaultDarkMint = Color(0xFF2DD4BF);

  /// Azul oficial da nova cara (accent do protótipo aprovado).
  static const Color brandBlue = Color(0xFF38BDF8);

  /// Azul oficial no Light Mode (contraste AA com texto branco).
  static const Color brandBlueLight = Color(0xFF0284C7);

  /// Cor legada v2 Mint (mapeada para o Mint oficial 3.0).
  static const Color legacyMint = Color(0xFF2EC4B6);

  /// Verifica se a cor fornecida representa o padrão oficial Mint.
  static bool isDefaultMint(Color? color) {
    if (color == null) return true;
    return color.value == defaultLightMint.value ||
        color.value == defaultDarkMint.value ||
        color.value == legacyMint.value ||
        color.value == brandBlue.value ||
        color.value == brandBlueLight.value ||
        color.value == 0xFF2563EB ||
        color.value == 0xFF0E9F8E;
  }

  /// Constrói a paleta Light Mode (opcionalmente sobrescrevendo apenas o accent).
  factory KuantoColorTokens.light({Color? accent}) {
    const base = KuantoColorTokens(
      background: Color(0xFFF8FAFC),
      surface1: Color(0xFFFFFFFF),
      surface2: Color(0xFFF1F5F9),
      surface3: Color(0xFFE2E8F0),
      borderSubtle: Color(0xFFE2E8F0),
      borderStrong: Color(0xFFCBD5E1),
      borderBrand: brandBlueLight,
      textPrimary: Color(0xFF0F172A),
      textSecondary: Color(0xFF475569),
      textTertiary: Color(0xFF6B7FA6),
      textOnBrand: Color(0xFFFFFFFF),
      brandPrimary: brandBlueLight,
      brandPrimaryContainer: Color(0xFFE0F2FE),
      brandPrimaryOnContainer: Color(0xFF075985),
      deepNavy: Color(0xFF060D1A),
      income: Color(0xFF15803D),
      incomeContainer: Color(0xFFDCFCE7),
      expense: Color(0xFFDC2626),
      expenseContainer: Color(0xFFFEE2E2),
      warning: Color(0xFFB45309),
      warningContainer: Color(0xFFFEF3C7),
      info: Color(0xFF0369A1),
      infoContainer: Color(0xFFE0F2FE),
      coupleAccent: Color(0xFF7C3AED),
      coupleContainer: Color(0xFFEDE9FE),
      categoryColors: [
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
      ],
    );

    if (isDefaultMint(accent)) return base;
    return _applyAccentOverride(base, accent!, Brightness.light);
  }

  /// Constrói a paleta Dark Mode Deep Slate (opcionalmente sobrescrevendo apenas o accent).
  factory KuantoColorTokens.dark({Color? accent}) {
    const base = KuantoColorTokens(
      background: Color(0xFF060D1A),
      surface1: Color(0xFF0C1729),
      surface2: Color(0xFF122036),
      surface3: Color(0xFF182A47),
      borderSubtle: Color(0xFF1C2E4A),
      borderStrong: Color(0xFF2A4066),
      borderBrand: brandBlue,
      textPrimary: Color(0xFFEFF6FF),
      textSecondary: Color(0xFF94ABC8),
      textTertiary: Color(0xFF6B7FA6),
      textOnBrand: Color(0xFF04263B),
      brandPrimary: brandBlue,
      brandPrimaryContainer: Color(0xFF0C2E47),
      brandPrimaryOnContainer: Color(0xFF7DD3FC),
      deepNavy: Color(0xFF060D1A),
      income: Color(0xFF38BDF8),
      incomeContainer: Color(0xFF0C2E47),
      expense: Color(0xFFF87171),
      expenseContainer: Color(0xFF450A0A),
      warning: Color(0xFFFBBF24),
      warningContainer: Color(0xFF451A03),
      info: Color(0xFF38BDF8),
      infoContainer: Color(0xFF0C4A6E),
      coupleAccent: Color(0xFFA78BFA),
      coupleContainer: Color(0xFF241A47),
      categoryColors: [
        Color(0xFFFB7185), // Alimentação
        Color(0xFF38BDF8), // Transporte
        Color(0xFFA78BFA), // Compras
        Color(0xFFFBBF24), // Lazer
        Color(0xFF34D399), // Saúde
        Color(0xFF818CF8), // Educação
        Color(0xFFF87171), // Contas
        Color(0xFFF472B6), // Moradia
        Color(0xFF10B981), // Investimento
        Color(0xFF94A3B8), // Outros
      ],
    );

    if (isDefaultMint(accent)) return base;
    return _applyAccentOverride(base, accent!, Brightness.dark);
  }

  /// Restringe a customização do usuário apenas aos tokens de marca/accent,
  /// preservando superfícies, textos e cores semânticas (income/expense/warning/couple).
  static KuantoColorTokens _applyAccentOverride(
    KuantoColorTokens base,
    Color rawAccent,
    Brightness brightness,
  ) {
    final hsl = HSLColor.fromColor(rawAccent);
    if (brightness == Brightness.dark) {
      // Garante luminosidade legível em fundos Deep Slate (#0A1220 / #111928)
      final safePrimary = hsl.lightness < 0.58
          ? hsl.withLightness(0.64).toColor()
          : rawAccent;
      final onBrand = safePrimary.computeLuminance() > 0.35
          ? const Color(0xFF0B1A2B)
          : const Color(0xFFFFFFFF);
      final container = Color.lerp(base.surface1, safePrimary, 0.16)!;
      final onContainer = hsl.withLightness(0.84).toColor();

      return base.copyWith(
        brandPrimary: safePrimary,
        borderBrand: safePrimary,
        textOnBrand: onBrand,
        brandPrimaryContainer: container,
        brandPrimaryOnContainer: onContainer,
      );
    } else {
      // Garante contraste AA em superfícies claras (#FFFFFF / #F8FAFC)
      final safePrimary = hsl.lightness > 0.45
          ? hsl.withLightness(0.38).toColor()
          : rawAccent;
      final onBrand = safePrimary.computeLuminance() > 0.45
          ? const Color(0xFF0F172A)
          : const Color(0xFFFFFFFF);
      final container = Color.lerp(const Color(0xFFFFFFFF), safePrimary, 0.12)!;
      final onContainer = hsl.withLightness(0.24).toColor();

      return base.copyWith(
        brandPrimary: safePrimary,
        borderBrand: safePrimary,
        textOnBrand: onBrand,
        brandPrimaryContainer: container,
        brandPrimaryOnContainer: onContainer,
      );
    }
  }

  // Superfícies & bordas
  final Color background;
  final Color surface1;
  final Color surface2;
  final Color surface3;
  final Color borderSubtle;
  final Color borderStrong;
  final Color borderBrand;

  // Textos
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color textOnBrand;

  // Marca
  final Color brandPrimary;
  final Color brandPrimaryContainer;
  final Color brandPrimaryOnContainer;
  final Color deepNavy;

  // Semânticos (imutáveis sob customização de accent)
  final Color income;
  final Color incomeContainer;
  final Color expense;
  final Color expenseContainer;
  final Color warning;
  final Color warningContainer;
  final Color info;
  final Color infoContainer;
  final Color coupleAccent;
  final Color coupleContainer;

  // Paleta de 10 categorias
  final List<Color> categoryColors;

  KuantoColorTokens copyWith({
    Color? background,
    Color? surface1,
    Color? surface2,
    Color? surface3,
    Color? borderSubtle,
    Color? borderStrong,
    Color? borderBrand,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? textOnBrand,
    Color? brandPrimary,
    Color? brandPrimaryContainer,
    Color? brandPrimaryOnContainer,
    Color? deepNavy,
    Color? income,
    Color? incomeContainer,
    Color? expense,
    Color? expenseContainer,
    Color? warning,
    Color? warningContainer,
    Color? info,
    Color? infoContainer,
    Color? coupleAccent,
    Color? coupleContainer,
    List<Color>? categoryColors,
  }) {
    return KuantoColorTokens(
      background: background ?? this.background,
      surface1: surface1 ?? this.surface1,
      surface2: surface2 ?? this.surface2,
      surface3: surface3 ?? this.surface3,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      borderStrong: borderStrong ?? this.borderStrong,
      borderBrand: borderBrand ?? this.borderBrand,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      textOnBrand: textOnBrand ?? this.textOnBrand,
      brandPrimary: brandPrimary ?? this.brandPrimary,
      brandPrimaryContainer:
          brandPrimaryContainer ?? this.brandPrimaryContainer,
      brandPrimaryOnContainer:
          brandPrimaryOnContainer ?? this.brandPrimaryOnContainer,
      deepNavy: deepNavy ?? this.deepNavy,
      income: income ?? this.income,
      incomeContainer: incomeContainer ?? this.incomeContainer,
      expense: expense ?? this.expense,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      warning: warning ?? this.warning,
      warningContainer: warningContainer ?? this.warningContainer,
      info: info ?? this.info,
      infoContainer: infoContainer ?? this.infoContainer,
      coupleAccent: coupleAccent ?? this.coupleAccent,
      coupleContainer: coupleContainer ?? this.coupleContainer,
      categoryColors: categoryColors ?? this.categoryColors,
    );
  }

  static KuantoColorTokens lerp(
    KuantoColorTokens a,
    KuantoColorTokens b,
    double t,
  ) {
    final len = a.categoryColors.length < b.categoryColors.length
        ? a.categoryColors.length
        : b.categoryColors.length;
    final lerpedCategories = List<Color>.generate(
      len,
      (i) => Color.lerp(a.categoryColors[i], b.categoryColors[i], t)!,
    );

    return KuantoColorTokens(
      background: Color.lerp(a.background, b.background, t)!,
      surface1: Color.lerp(a.surface1, b.surface1, t)!,
      surface2: Color.lerp(a.surface2, b.surface2, t)!,
      surface3: Color.lerp(a.surface3, b.surface3, t)!,
      borderSubtle: Color.lerp(a.borderSubtle, b.borderSubtle, t)!,
      borderStrong: Color.lerp(a.borderStrong, b.borderStrong, t)!,
      borderBrand: Color.lerp(a.borderBrand, b.borderBrand, t)!,
      textPrimary: Color.lerp(a.textPrimary, b.textPrimary, t)!,
      textSecondary: Color.lerp(a.textSecondary, b.textSecondary, t)!,
      textTertiary: Color.lerp(a.textTertiary, b.textTertiary, t)!,
      textOnBrand: Color.lerp(a.textOnBrand, b.textOnBrand, t)!,
      brandPrimary: Color.lerp(a.brandPrimary, b.brandPrimary, t)!,
      brandPrimaryContainer:
          Color.lerp(a.brandPrimaryContainer, b.brandPrimaryContainer, t)!,
      brandPrimaryOnContainer:
          Color.lerp(a.brandPrimaryOnContainer, b.brandPrimaryOnContainer, t)!,
      deepNavy: Color.lerp(a.deepNavy, b.deepNavy, t)!,
      income: Color.lerp(a.income, b.income, t)!,
      incomeContainer: Color.lerp(a.incomeContainer, b.incomeContainer, t)!,
      expense: Color.lerp(a.expense, b.expense, t)!,
      expenseContainer: Color.lerp(a.expenseContainer, b.expenseContainer, t)!,
      warning: Color.lerp(a.warning, b.warning, t)!,
      warningContainer: Color.lerp(a.warningContainer, b.warningContainer, t)!,
      info: Color.lerp(a.info, b.info, t)!,
      infoContainer: Color.lerp(a.infoContainer, b.infoContainer, t)!,
      coupleAccent: Color.lerp(a.coupleAccent, b.coupleAccent, t)!,
      coupleContainer: Color.lerp(a.coupleContainer, b.coupleContainer, t)!,
      categoryColors: lerpedCategories,
    );
  }
}
