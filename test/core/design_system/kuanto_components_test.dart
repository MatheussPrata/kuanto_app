import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kuanto_app/core/design_system/design_system.dart';

Widget _wrap(Widget child, {bool dark = true}) {
  return MaterialApp(
    theme: KuantoThemeData.light(),
    darkTheme: KuantoThemeData.dark(),
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  setUpAll(() async {
    await initializeDateFormatting('pt_BR');
  });

  group('KuantoMoneyText', () {
    testWidgets('formata pt-BR com sinal e oculta no Modo Privacidade',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              KuantoMoneyText(
                amount: 12340.5,
                size: KuantoMoneySize.hero,
              ),
              KuantoMoneyText(
                amount: 420.9,
                size: KuantoMoneySize.row,
                tone: KuantoMoneyTone.income,
                showSign: true,
              ),
              KuantoMoneyText(
                amount: 12340.5,
                isPrivate: true,
              ),
            ],
          ),
        ),
      );

      expect(find.text('R\$ 12.340,50'), findsOneWidget);
      expect(find.text('+R\$ 420,90'), findsOneWidget);
      expect(find.text('R\$ •••••'), findsOneWidget);
    });
  });

  group('KuantoProgressBar', () {
    testWidgets('exibe rótulos acessíveis No previsto, Atenção e Excedido',
        (tester) async {
      await tester.pumpWidget(
        _wrap(
          const Column(
            children: [
              KuantoProgressBar(
                progress: 0.42,
                showPercentage: true,
                showStatusLabel: true,
              ),
              KuantoProgressBar(
                progress: 0.92,
                showPercentage: true,
                showStatusLabel: true,
              ),
              KuantoProgressBar(
                progress: 1.15,
                showPercentage: true,
                showStatusLabel: true,
              ),
              KuantoProgressBar(
                progress: 0.4,
                secondaryProgress: 0.35,
              ),
            ],
          ),
          dark: false,
        ),
      );

      expect(find.text('No previsto'), findsOneWidget);
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('Atenção'), findsOneWidget);
      expect(find.text('92%'), findsOneWidget);
      expect(find.text('Excedido'), findsOneWidget);
      expect(find.text('115%'), findsOneWidget);
    });
  });

  group('KuantoToggleGroup e KuantoSegmentedControl', () {
    testWidgets('alterna Individual ↔ Casal', (tester) async {
      var mode = KuantoScopeMode.individual;
      await tester.pumpWidget(
        _wrap(
          StatefulBuilder(
            builder: (context, setState) => KuantoToggleGroup(
              value: mode,
              onChanged: (next) => setState(() => mode = next),
            ),
          ),
        ),
      );

      expect(mode, KuantoScopeMode.individual);
      await tester.tap(find.text('Casal'));
      await tester.pumpAndSettle();
      expect(mode, KuantoScopeMode.couple);
    });
  });

  group('KuantoPrimaryButton, KuantoCard e KuantoTransactionTile', () {
    testWidgets('dispara callbacks e respeita loading/disabled', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              KuantoPrimaryButton(
                label: 'Salvar',
                onPressed: () => taps++,
              ),
              KuantoPrimaryButton(
                label: 'Carregando',
                isLoading: true,
                onPressed: () => taps++,
              ),
              KuantoCard(
                variant: KuantoCardVariant.couple,
                onTap: () => taps++,
                child: const Text('Cofre Japão'),
              ),
              KuantoTransactionTile(
                title: 'Supermercado',
                subtitle: 'Hoje • Alimentação',
                amount: 185.40,
                isCouple: true,
                onTap: () => taps++,
              ),
            ],
          ),
        ),
      );

      await tester.tap(find.text('Salvar'));
      await tester.tap(find.text('Cofre Japão'));
      await tester.tap(find.text('Supermercado'));
      await tester.pump();

      expect(taps, 3);
      expect(find.text('Casal'), findsOneWidget);
      expect(find.text('-R\$ 185,40'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('KuantoTextField, KuantoEmptyState, KuantoSkeleton e Chrome', () {
    testWidgets('renderiza estado de erro com ícone e empty state com CTA',
        (tester) async {
      var ctaPressed = false;
      await tester.pumpWidget(
        _wrap(
          Column(
            children: [
              const KuantoTextField(
                label: 'Valor',
                hint: '0,00',
                errorText: 'Informe um valor válido',
              ),
              const KuantoSkeleton.card(height: 60),
              const KuantoAvatar(initials: 'M', partnerInitials: 'A'),
              const KuantoBadge(count: 3),
              KuantoEmptyState(
                icon: Icons.receipt_long_rounded,
                title: 'Sem lançamentos',
                subtitle: 'Comece registrando sua primeira despesa.',
                actionLabel: 'Novo lançamento',
                onAction: () => ctaPressed = true,
              ),
            ],
          ),
          dark: false,
        ),
      );

      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      expect(find.text('Informe um valor válido'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('M'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);

      await tester.tap(find.text('Novo lançamento'));
      await tester.pump();
      expect(ctaPressed, isTrue);
    });
  });
}
