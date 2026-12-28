import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/utils/card_transaction_grouper.dart';

Transaction _tx({
  required String id,
  required double amount,
  required String description,
  required DateTime date,
  bool isExpense = true,
  String? creditCardId,
  String paymentMethod = PaymentMethods.creditCard,
}) {
  return Transaction(
    id: id,
    userId: 'user-1',
    amount: amount,
    description: description,
    date: date,
    creditCardId: creditCardId,
    paymentMethod: paymentMethod,
    isExpense: isExpense,
    createdAt: date,
    updatedAt: date,
  );
}

CreditCardItem _card({
  required String id,
  required String name,
  required int color,
  String lastFourDigits = '',
}) {
  return CreditCardItem(
    id: id,
    name: name,
    color: color,
    lastFourDigits: lastFourDigits,
  );
}

void main() {
  final nubank = _card(
    id: 'card-nubank',
    name: 'Nubank',
    color: 0xFF820AD1,
    lastFourDigits: '1234',
  );
  final inter = _card(
    id: 'card-inter',
    name: 'Inter',
    color: 0xFFFF7A00,
    lastFourDigits: '4321',
  );

  DateTime day(int d) => DateTime(2026, 11, d);

  group('CardTransactionGrouper.group', () {
    test('mantém lançamentos fora do cartão como entradas individuais na ordem',
        () {
      final pix = _tx(
        id: 'pix',
        amount: 20,
        description: 'Pix enviado',
        date: day(5),
        paymentMethod: PaymentMethods.pix,
      );
      final money = _tx(
        id: 'money',
        amount: 30,
        description: 'Dinheiro',
        date: day(4),
        paymentMethod: PaymentMethods.money,
      );
      final noMethod = _tx(
        id: 'empty',
        amount: 40,
        description: 'Sem forma de pagamento',
        date: day(3),
        paymentMethod: '',
      );

      final entries = CardTransactionGrouper.group(
        [pix, money, noMethod],
        cardsById: const <String, CreditCardItem>{},
      );

      expect(entries, hasLength(3));
      expect(entries, everyElement(isA<SingleTransactionEntry>()));
      expect(
        entries
            .cast<SingleTransactionEntry>()
            .map((e) => e.transaction.id)
            .toList(),
        ['pix', 'money', 'empty'],
      );
    });

    test('agrupa compras do mesmo cartão na posição da primeira ocorrência',
        () {
      final firstPurchase = _tx(
        id: 'nubank-1',
        amount: 100,
        description: 'Compra A',
        date: day(10),
        creditCardId: nubank.id,
      );
      final pix = _tx(
        id: 'pix',
        amount: 25,
        description: 'Pix',
        date: day(9),
        paymentMethod: PaymentMethods.pix,
      );
      final secondPurchase = _tx(
        id: 'nubank-2',
        amount: 50,
        description: 'Compra B',
        date: day(8),
        creditCardId: nubank.id,
      );

      final entries = CardTransactionGrouper.group(
        [firstPurchase, pix, secondPurchase],
        cardsById: {nubank.id: nubank},
      );

      expect(entries, hasLength(2));
      expect(entries[0], isA<CardGroupEntry>());
      expect(entries[1], isA<SingleTransactionEntry>());

      final group = entries[0] as CardGroupEntry;
      expect(group.creditCardId, nubank.id);
      expect(group.card, same(nubank));
      expect(group.displayName, 'Nubank');
      expect(group.cardColor, nubank.cardColor);
      expect(group.count, 2);
      expect(group.transactions, hasLength(2));
      expect(group.netExpenseTotal, closeTo(150, 0.001));
      expect(group.latestDate, day(10));

      final single = entries[1] as SingleTransactionEntry;
      expect(single.transaction.id, 'pix');
    });

    test('separa múltiplos cartões distintos em um grupo por cartão', () {
      final entries = CardTransactionGrouper.group(
        [
          _tx(
            id: 'nubank-1',
            amount: 100,
            description: 'Nubank 1',
            date: day(10),
            creditCardId: nubank.id,
          ),
          _tx(
            id: 'inter-1',
            amount: 80,
            description: 'Inter 1',
            date: day(9),
            creditCardId: inter.id,
          ),
          _tx(
            id: 'nubank-2',
            amount: 50,
            description: 'Nubank 2',
            date: day(8),
            creditCardId: nubank.id,
          ),
          _tx(
            id: 'inter-2',
            amount: 20,
            description: 'Inter 2',
            date: day(7),
            creditCardId: inter.id,
          ),
        ],
        cardsById: {
          nubank.id: nubank,
          inter.id: inter,
        },
      );

      expect(entries, hasLength(2));
      final groups = entries.cast<CardGroupEntry>().toList();

      expect(groups[0].displayName, 'Nubank');
      expect(groups[0].cardColor, nubank.cardColor);
      expect(groups[0].netExpenseTotal, closeTo(150, 0.001));
      expect(groups[0].count, 2);

      expect(groups[1].displayName, 'Inter');
      expect(groups[1].cardColor, inter.cardColor);
      expect(groups[1].netExpenseTotal, closeTo(100, 0.001));
      expect(groups[1].count, 2);
    });

    test('agrupa compras de cartão sem creditCardId no grupo fallback', () {
      final entries = CardTransactionGrouper.group(
        [
          _tx(
            id: 'unassigned-1',
            amount: 40,
            description: 'Mercado',
            date: day(10),
            creditCardId: null,
            paymentMethod: PaymentMethods.creditCard,
          ),
          _tx(
            id: 'unassigned-2',
            amount: 60,
            description: 'Posto',
            date: day(9),
            creditCardId: null,
            paymentMethod: PaymentMethods.creditCard,
          ),
          _tx(
            id: 'pix',
            amount: 15,
            description: 'Pix',
            date: day(8),
            creditCardId: null,
            paymentMethod: PaymentMethods.pix,
          ),
        ],
        cardsById: const <String, CreditCardItem>{},
      );

      expect(entries, hasLength(2));
      final group = entries.whereType<CardGroupEntry>().single;

      expect(group.groupKey, CardTransactionGrouper.unassignedCardGroupKey);
      expect(group.creditCardId, isNull);
      expect(group.card, isNull);
      expect(group.displayName, 'Cartão de Crédito');
      expect(group.cardColor, isA<Color>());
      expect(group.count, 2);
      expect(group.netExpenseTotal, closeTo(100, 0.001));

      final single = entries.whereType<SingleTransactionEntry>().single;
      expect(single.transaction.id, 'pix');
    });

    test('calcula o total líquido descontando estornos do mesmo cartão', () {
      final entries = CardTransactionGrouper.group(
        [
          _tx(
            id: 'purchase-1',
            amount: 200,
            description: 'Compra 1',
            date: day(10),
            creditCardId: nubank.id,
          ),
          _tx(
            id: 'purchase-2',
            amount: 50,
            description: 'Compra 2',
            date: day(9),
            creditCardId: nubank.id,
          ),
          _tx(
            id: 'refund',
            amount: 30,
            description: 'Estorno',
            date: day(8),
            creditCardId: nubank.id,
            isExpense: false,
          ),
        ],
        cardsById: {nubank.id: nubank},
      );

      final group = entries.whereType<CardGroupEntry>().single;
      expect(group.netExpenseTotal, closeTo(220, 0.001));
      expect(group.count, 3);
      expect(group.transactions, hasLength(3));
    });

    test('ordena as transações internas do grupo por data decrescente', () {
      final entries = CardTransactionGrouper.group(
        [
          _tx(
            id: 'oldest',
            amount: 10,
            description: 'Antiga',
            date: day(5),
            creditCardId: nubank.id,
          ),
          _tx(
            id: 'newest',
            amount: 20,
            description: 'Recente',
            date: day(20),
            creditCardId: nubank.id,
          ),
          _tx(
            id: 'middle',
            amount: 30,
            description: 'Meio',
            date: day(10),
            creditCardId: nubank.id,
          ),
        ],
        cardsById: {nubank.id: nubank},
      );

      final group = entries.whereType<CardGroupEntry>().single;
      expect(
        group.transactions.map((t) => t.id).toList(),
        ['newest', 'middle', 'oldest'],
      );
      final dates = group.transactions.map((t) => t.date).toList();
      for (var i = 1; i < dates.length; i++) {
        expect(dates[i].isBefore(dates[i - 1]), isTrue);
      }
      expect(group.latestDate, day(20));
    });
  });
}
