import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Tokens tipográficos do Kuanto 3.0.
///
/// Combina **Plus Jakarta Sans** (display, títulos, valores hero/card)
/// com **Inter** (corpo, rótulos, valores em linha), garantindo
/// `FontFeature.tabularFigures()` em todos os números financeiros.
@immutable
class KuantoTypography {
  const KuantoTypography({
    required this.displayHero,
    required this.h1,
    required this.h2,
    required this.h3,
    required this.bodyLg,
    required this.bodyMd,
    required this.bodySm,
    required this.labelLg,
    required this.labelMd,
    required this.caption,
    required this.moneyHero,
    required this.moneyCard,
    required this.moneyRow,
  });

  /// Constrói a escala tipográfica com as cores de texto do tema ativo.
  factory KuantoTypography.fromColors({
    required Color primaryText,
    required Color secondaryText,
  }) {
    const tabular = [FontFeature.tabularFigures()];

    TextStyle display(
      double size,
      double heightPx,
      FontWeight weight, {
      double letterSpacing = 0,
      Color? color,
      List<FontFeature>? fontFeatures,
    }) {
      return GoogleFonts.plusJakartaSans(
        fontSize: size,
        height: heightPx / size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: color ?? primaryText,
        fontFeatures: fontFeatures,
      );
    }

    TextStyle body(
      double size,
      double heightPx,
      FontWeight weight, {
      double letterSpacing = 0,
      Color? color,
      List<FontFeature>? fontFeatures,
    }) {
      return GoogleFonts.inter(
        fontSize: size,
        height: heightPx / size,
        fontWeight: weight,
        letterSpacing: letterSpacing,
        color: color ?? primaryText,
        fontFeatures: fontFeatures,
      );
    }

    return KuantoTypography(
      displayHero: display(48, 56, FontWeight.w700, letterSpacing: -0.96),
      h1: display(32, 40, FontWeight.w600, letterSpacing: -0.32),
      h2: display(24, 32, FontWeight.w600, letterSpacing: -0.24),
      h3: display(20, 28, FontWeight.w600),
      bodyLg: body(16, 24, FontWeight.w400),
      bodyMd: body(14, 20, FontWeight.w400),
      bodySm: body(12, 16, FontWeight.w400, color: secondaryText),
      labelLg: body(14, 20, FontWeight.w500),
      labelMd: body(12, 16, FontWeight.w500),
      caption: body(
        11,
        14,
        FontWeight.w400,
        letterSpacing: 0.11,
        color: secondaryText,
      ),
      moneyHero: display(
        40,
        48,
        FontWeight.w700,
        letterSpacing: -0.8,
        fontFeatures: tabular,
      ),
      moneyCard: display(
        24,
        32,
        FontWeight.w600,
        letterSpacing: -0.24,
        fontFeatures: tabular,
      ),
      moneyRow: body(
        16,
        20,
        FontWeight.w500,
        fontFeatures: tabular,
      ),
    );
  }

  final TextStyle displayHero;
  final TextStyle h1;
  final TextStyle h2;
  final TextStyle h3;
  final TextStyle bodyLg;
  final TextStyle bodyMd;
  final TextStyle bodySm;
  final TextStyle labelLg;
  final TextStyle labelMd;
  final TextStyle caption;
  final TextStyle moneyHero;
  final TextStyle moneyCard;
  final TextStyle moneyRow;

  /// Converte os tokens em um [TextTheme] Material 3 com figuras tabulares.
  TextTheme toTextTheme() {
    const tabular = [FontFeature.tabularFigures()];
    TextStyle t(TextStyle s) => s.copyWith(fontFeatures: tabular);

    return TextTheme(
      displayLarge: t(displayHero),
      displayMedium: t(moneyHero),
      displaySmall: t(h1),
      headlineLarge: t(h1),
      headlineMedium: t(h2),
      headlineSmall: t(h3),
      titleLarge: t(h3),
      titleMedium: t(bodyLg.copyWith(fontWeight: FontWeight.w600)),
      titleSmall: t(labelLg.copyWith(fontWeight: FontWeight.w600)),
      bodyLarge: t(bodyLg),
      bodyMedium: t(bodyMd),
      bodySmall: t(bodySm),
      labelLarge: t(labelLg),
      labelMedium: t(labelMd),
      labelSmall: t(caption),
    );
  }

  KuantoTypography copyWith({
    TextStyle? displayHero,
    TextStyle? h1,
    TextStyle? h2,
    TextStyle? h3,
    TextStyle? bodyLg,
    TextStyle? bodyMd,
    TextStyle? bodySm,
    TextStyle? labelLg,
    TextStyle? labelMd,
    TextStyle? caption,
    TextStyle? moneyHero,
    TextStyle? moneyCard,
    TextStyle? moneyRow,
  }) {
    return KuantoTypography(
      displayHero: displayHero ?? this.displayHero,
      h1: h1 ?? this.h1,
      h2: h2 ?? this.h2,
      h3: h3 ?? this.h3,
      bodyLg: bodyLg ?? this.bodyLg,
      bodyMd: bodyMd ?? this.bodyMd,
      bodySm: bodySm ?? this.bodySm,
      labelLg: labelLg ?? this.labelLg,
      labelMd: labelMd ?? this.labelMd,
      caption: caption ?? this.caption,
      moneyHero: moneyHero ?? this.moneyHero,
      moneyCard: moneyCard ?? this.moneyCard,
      moneyRow: moneyRow ?? this.moneyRow,
    );
  }

  static KuantoTypography lerp(
    KuantoTypography a,
    KuantoTypography b,
    double t,
  ) {
    return KuantoTypography(
      displayHero: TextStyle.lerp(a.displayHero, b.displayHero, t)!,
      h1: TextStyle.lerp(a.h1, b.h1, t)!,
      h2: TextStyle.lerp(a.h2, b.h2, t)!,
      h3: TextStyle.lerp(a.h3, b.h3, t)!,
      bodyLg: TextStyle.lerp(a.bodyLg, b.bodyLg, t)!,
      bodyMd: TextStyle.lerp(a.bodyMd, b.bodyMd, t)!,
      bodySm: TextStyle.lerp(a.bodySm, b.bodySm, t)!,
      labelLg: TextStyle.lerp(a.labelLg, b.labelLg, t)!,
      labelMd: TextStyle.lerp(a.labelMd, b.labelMd, t)!,
      caption: TextStyle.lerp(a.caption, b.caption, t)!,
      moneyHero: TextStyle.lerp(a.moneyHero, b.moneyHero, t)!,
      moneyCard: TextStyle.lerp(a.moneyCard, b.moneyCard, t)!,
      moneyRow: TextStyle.lerp(a.moneyRow, b.moneyRow, t)!,
    );
  }
}
