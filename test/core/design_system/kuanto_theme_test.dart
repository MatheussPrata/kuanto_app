import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  group('KuantoColorTokens — Contraste WCAG AA/AAA', () {
    test('Dark Mode (Deep Slate) atende WCAG AA (>= 4.5:1) em texto e semântica',
        () {
      final c = KuantoColorTokens.dark();

      expect(_contrastRatio(c.textPrimary, c.background), greaterThanOrEqualTo(7.0));
      expect(_contrastRatio(c.textPrimary, c.surface1), greaterThanOrEqualTo(7.0));
      expect(_contrastRatio(c.textSecondary, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.textOnBrand, c.brandPrimary), greaterThanOrEqualTo(7.0));
      expect(
        _contrastRatio(c.brandPrimaryOnContainer, c.brandPrimaryContainer),
        greaterThanOrEqualTo(7.0),
      );
      expect(_contrastRatio(c.income, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.expense, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.warning, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.info, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.coupleAccent, c.surface1), greaterThanOrEqualTo(4.5));
    });

    test('Light Mode atende WCAG AA (>= 4.5:1) em texto e semântica', () {
      final c = KuantoColorTokens.light();

      expect(_contrastRatio(c.textPrimary, c.background), greaterThanOrEqualTo(7.0));
      expect(_contrastRatio(c.textPrimary, c.surface1), greaterThanOrEqualTo(7.0));
      expect(_contrastRatio(c.textSecondary, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.textSecondary, c.surface2), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.textOnBrand, c.brandPrimary), greaterThanOrEqualTo(4.5));
      expect(
        _contrastRatio(c.brandPrimaryOnContainer, c.brandPrimaryContainer),
        greaterThanOrEqualTo(7.0),
      );
      expect(_contrastRatio(c.income, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.expense, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.warning, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.info, c.surface1), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(c.coupleAccent, c.surface1), greaterThanOrEqualTo(4.5));
    });

    test(
        'Customização de accent altera apenas marca e preserva superfícies e semânticos',
        () {
      const customOrange = Color(0xFFF97316);

      for (final isDark in [false, true]) {
        final base =
            isDark ? KuantoColorTokens.dark() : KuantoColorTokens.light();
        final custom = isDark
            ? KuantoColorTokens.dark(accent: customOrange)
            : KuantoColorTokens.light(accent: customOrange);

        // Marca alterada
        expect(custom.brandPrimary, isNot(base.brandPrimary));
        expect(custom.borderBrand, equals(custom.brandPrimary));

        // Superfícies, textos e semânticos 100% preservados
        expect(custom.background, equals(base.background));
        expect(custom.surface1, equals(base.surface1));
        expect(custom.surface2, equals(base.surface2));
        expect(custom.surface3, equals(base.surface3));
        expect(custom.textPrimary, equals(base.textPrimary));
        expect(custom.textSecondary, equals(base.textSecondary));
        expect(custom.income, equals(base.income));
        expect(custom.expense, equals(base.expense));
        expect(custom.warning, equals(base.warning));
        expect(custom.info, equals(base.info));
        expect(custom.coupleAccent, equals(base.coupleAccent));

        // Contraste garantido no botão com o accent customizado
        expect(
          _contrastRatio(custom.textOnBrand, custom.brandPrimary),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('Ponte de compatibilidade app_theme expõe Mint oficial como padrão',
        () {
      expect(kThemeSeedColors.first, equals(KuantoColorTokens.defaultLightMint));
      final light = buildLightTheme(KuantoColorTokens.defaultLightMint);
      final dark = buildDarkTheme(KuantoColorTokens.defaultLightMint);

      expect(light.extension<KuantoTheme>(), isNotNull);
      expect(dark.extension<KuantoTheme>(), isNotNull);
      expect(
        dark.extension<KuantoTheme>()!.colors.background,
        equals(const Color(0xFF0A1220)),
      );
      expect(
        dark.extension<KuantoTheme>()!.colors.brandPrimary,
        equals(const Color(0xFF2DD4BF)),
      );
    });
  });
}
