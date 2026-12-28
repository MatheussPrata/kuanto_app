import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/features/auth/ui/pages/login_page.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';

void main() {
  testWidgets('login limpo: Kuanto, entrar, sem convidado nem continuar', (
    tester,
  ) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (call) async => null,
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildDarkTheme(KuantoColorTokens.brandBlue),
          home: const LoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kuanto'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.textContaining('Continuar como'), findsNothing);
    expect(find.textContaining('sem conta'), findsNothing);
    expect(find.textContaining('Convidado'), findsNothing);
    expect(find.textContaining('Kuanto Novo'), findsNothing);
  });

  testWidgets('estado vazio desenhado com icone, titulo e acao', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildDarkTheme(KuantoColorTokens.brandBlue),
        home: Scaffold(
          body: NovoEmpty(
            icon: Icons.people_outline_rounded,
            title: 'Nada por aqui',
            subtitle: 'Quando houver algo, aparece aqui.',
            actionLabel: 'Começar',
            onAction: () => tapped = true,
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.people_outline_rounded), findsOneWidget);
    expect(find.text('Nada por aqui'), findsOneWidget);
    await tester.tap(find.text('Começar'));
    expect(tapped, isTrue);
  });

  test('tokens da nova cara', () {
    final dark = KuantoColorTokens.dark(accent: KuantoColorTokens.brandBlue);
    expect(dark.background, const Color(0xFF060D1A));
    expect(dark.surface1, const Color(0xFF0C1729));
    expect(dark.brandPrimary, const Color(0xFF38BDF8));
    expect(dark.coupleAccent, const Color(0xFFA78BFA));
    expect(dark.textOnBrand, const Color(0xFF04263B));
  });
}
