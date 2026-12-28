import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/mais_novo_page.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';

void main() {
  testWidgets('Funcionalidades lista o que o Kuanto Novo faz', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(const Color(0xFF2563EB)),
        home: const FeaturesNovoPage(),
      ),
    );
    expect(find.text('Funcionalidades'), findsWidgets);
    expect(find.text('Início estilo banco'), findsOneWidget);
    expect(find.text('Lançamento rápido'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Exportar JSON'), 300);
    expect(find.text('Exportar JSON'), findsOneWidget);
  });

  testWidgets('seletor de pessoa usa os nomes do casal', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLightTheme(const Color(0xFF2563EB)),
        home: Scaffold(
          body: PersonSelector(
            couple: const CoupleProfile(
              meName: 'Matheus',
              partnerName: 'Maria',
            ),
            value: 'me',
            onChanged: (v) => picked = v,
          ),
        ),
      ),
    );
    expect(find.text('Matheus'), findsOneWidget);
    await tester.tap(find.text('Maria'));
    expect(picked, 'partner');
  });
}
