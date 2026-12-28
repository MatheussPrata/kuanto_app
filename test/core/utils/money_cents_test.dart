import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/utils/money_cents.dart';

void main() {
  group('MoneyCents', () {
    test('fromDouble converte valores decimais para centavos com precisao', () {
      expect(MoneyCents.fromDouble(0.1), 10);
      expect(MoneyCents.fromDouble(0.2), 20);
      expect(MoneyCents.fromDouble(29.17), 2917);
      expect(MoneyCents.fromDouble(100.00), 10000);
    });

    test('addCents preserva precisao de 0.1 + 0.2', () {
      final result = MoneyCents.addCents(
        MoneyCents.fromDouble(0.1),
        MoneyCents.fromDouble(0.2),
      );

      expect(result, 30);
      expect(MoneyCents.toDouble(result), 0.3);
    });

    test('subtractCents opera em centavos inteiros', () {
      expect(MoneyCents.subtractCents(500, 199), 301);
    });

    test('splitInstallments distribui resto na primeira parcela', () {
      expect(MoneyCents.splitInstallments(10000, 3), [3334, 3333, 3333]);
    });

    test('splitInstallments garante soma exata do total', () {
      final parts = MoneyCents.splitInstallments(10000, 3);

      expect(parts.reduce(MoneyCents.addCents), 10000);
    });

    test('29.17 * 12 em centavos preserva total exato', () {
      final cents = MoneyCents.fromDouble(29.17);
      final total = List<int>.filled(12, cents).reduce(MoneyCents.addCents);

      expect(cents, 2917);
      expect(total, 35004);
      expect(MoneyCents.toDouble(total), 350.04);
    });

    test('toDouble e formatBrl convertem centavos para exibicao', () {
      expect(MoneyCents.toDouble(123456), 1234.56);
      expect(
        MoneyCents.formatBrl(123456).replaceAll('\u00A0', ' ').replaceAll('  ', ' '),
        r'R$ 1.234,56',
      );
    });

    test('splitInstallments rejeita contagem invalida', () {
      expect(() => MoneyCents.splitInstallments(100, 0), throwsArgumentError);
    });
  });
}
