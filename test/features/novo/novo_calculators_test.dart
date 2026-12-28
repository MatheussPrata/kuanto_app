import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/features/novo/data/novo_sync_payload.dart';
import 'package:kuanto_app/features/novo/models/novo_calculators.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

Transaction tx({
  required String id,
  required double amount,
  bool isExpense = true,
  bool isPaid = true,
  DateTime? date,
  String description = 'teste',
  String? categoryId,
  String? creditCardId,
}) {
  final now = date ?? DateTime(2026, 12, 10);
  return Transaction(
    id: id,
    userId: 'me',
    amount: amount,
    description: description,
    date: now,
    categoryId: categoryId,
    creditCardId: creditCardId,
    isExpense: isExpense,
    isPaid: isPaid,
    createdAt: now,
    updatedAt: now,
  );
}

NovoAccount account(String id, double initial) => NovoAccount(
  id: id,
  name: id,
  initialBalance: initial,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
);

void main() {
  group('saldo de conta', () {
    test('inicial + receita - despesa + transferência - aporte', () {
      final a = account('a', 1000);
      final b = account('b', 0);
      final data = NovoData(
        accounts: [a, b],
        transfers: [
          NovoTransfer(
            id: 't1',
            fromAccountId: 'a',
            toAccountId: 'b',
            amount: 200,
            date: DateTime(2026, 12, 1),
            createdAt: DateTime(2026, 12, 1),
            updatedAt: DateTime(2026, 12, 1),
          ),
        ],
        investmentMovements: [
          NovoInvestmentMovement(
            id: 'm1',
            investmentId: 'i1',
            accountId: 'a',
            amount: 100,
            date: DateTime(2026, 12, 2),
            createdAt: DateTime(2026, 12, 2),
            updatedAt: DateTime(2026, 12, 2),
          ),
        ],
        txExtras: {
          'tx1': TxExtra(
            transactionId: 'tx1',
            accountId: 'a',
            updatedAt: DateTime(2026, 12, 1),
          ),
          'tx2': TxExtra(
            transactionId: 'tx2',
            accountId: 'a',
            updatedAt: DateTime(2026, 12, 1),
          ),
          'tx3': TxExtra(
            transactionId: 'tx3',
            accountId: 'a',
            updatedAt: DateTime(2026, 12, 1),
          ),
        },
      );
      final transactions = [
        tx(id: 'tx1', amount: 500, isExpense: false),
        tx(id: 'tx2', amount: 300),
        // Cartão de crédito não mexe no saldo da conta (regra Fase 1).
        tx(id: 'tx3', amount: 999, creditCardId: 'card1'),
        // Pendente não entra.
        tx(id: 'tx4', amount: 50, isPaid: false),
      ];
      expect(accountBalance(a, transactions, data), 900);
      expect(accountBalance(b, transactions, data), 200);
      expect(totalAccountsBalance(transactions, data), 1100);
    });
  });

  group('acerto do casal', () {
    test('50/50, percentual e acerto registrado', () {
      final data = NovoData(
        txExtras: {
          'mercado': TxExtra(
            transactionId: 'mercado',
            paidBy: 'me',
            shared: true,
            splitPercentMe: 50,
            updatedAt: DateTime(2026, 12, 1),
          ),
          'aluguel': TxExtra(
            transactionId: 'aluguel',
            paidBy: 'partner',
            shared: true,
            splitPercentMe: 60,
            updatedAt: DateTime(2026, 12, 1),
          ),
          'solo': TxExtra(
            transactionId: 'solo',
            paidBy: 'me',
            shared: false,
            updatedAt: DateTime(2026, 12, 1),
          ),
        },
        settlements: [
          NovoSettlement(
            id: 's1',
            month: '2026-12',
            fromPerson: 'me',
            toPerson: 'partner',
            amount: 100,
            date: DateTime(2026, 12, 20),
            createdAt: DateTime(2026, 12, 20),
            updatedAt: DateTime(2026, 12, 20),
          ),
        ],
      );
      final transactions = [
        tx(id: 'mercado', amount: 400),
        tx(id: 'aluguel', amount: 1000),
        tx(id: 'solo', amount: 999),
      ];
      final calc = coupleSettlement(transactions, data, DateTime(2026, 12, 1));
      expect(calc.sharedTotal, 1400);
      expect(calc.mePaid, 400);
      expect(calc.partnerPaid, 1000);
      // Minha parte: 200 + 600 = 800. Paguei 400 => devo 400.
      // Acerto de 100 meu para parceiro reduz para 300 devidos.
      expect(calc.meShare, 800);
      expect(calc.netPartnerOwesMe, -300);
    });
  });

  group('dívidas e patrimônio', () {
    test('compromisso de 6 meses respeita parcelas restantes', () {
      final debt = NovoDebt(
        id: 'd1',
        name: 'moto',
        totalAmount: 1200,
        installmentAmount: 300,
        totalInstallments: 4,
        paidInstallments: 2,
        dueDay: 10,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      final commitment = debtCommitment([debt], DateTime(2026, 12, 1));
      expect(commitment.map((e) => e.total).toList(), [300, 300, 0, 0, 0, 0]);
      expect(debt.remainingAmount, 600);
    });

    test('dívida com parcelas pré-pagas não despaga ao pagar no app', () {
      final debt = NovoDebt(
        id: 'd2',
        name: 'carro',
        totalAmount: 1200,
        installmentAmount: 300,
        totalInstallments: 4,
        paidInstallments: 3,
        payments: [
          NovoDebtPayment(
            amount: 300,
            date: DateTime(2026, 12, 10),
            installmentNumber: 3,
          ),
        ],
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      );
      // 2 parcelas antes do app (600) + 1 no app (300) = faltam 300.
      expect(debt.remainingAmount, 300);
    });

    test('patrimônio = contas + investimentos + cofres - dívidas', () {
      final data = NovoData(
        accounts: [account('a', 1000)],
        investments: [
          NovoInvestment(
            id: 'i1',
            name: 'CDB',
            currentAmount: 500,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        ],
        debts: [
          NovoDebt(
            id: 'd1',
            name: 'empréstimo',
            totalAmount: 800,
            installmentAmount: 200,
            totalInstallments: 4,
            paidInstallments: 1,
            createdAt: DateTime(2026, 1, 1),
            updatedAt: DateTime(2026, 1, 1),
          ),
        ],
      );
      final p = patrimonio(const [], data, vaultsTotal: 300);
      expect(p.net, 1000 + 500 + 300 - 600);
    });
  });

  group('extrato', () {
    test('busca acha item de compra e filtros combinam', () {
      final data = NovoData(
        txExtras: {
          'compra': TxExtra(
            transactionId: 'compra',
            accountId: 'a',
            paidBy: 'partner',
            shared: true,
            updatedAt: DateTime(2026, 12, 1),
          ),
        },
      );
      final transactions = [
        tx(id: 'compra', amount: 150, description: 'Supermercado'),
        tx(
          id: 'salario',
          amount: 2500,
          isExpense: false,
          description: 'Salário',
        ),
      ];
      final byItem = filterExtrato(
        transactions,
        data,
        const ExtratoFilter(query: 'arroz'),
        receiptItemNames: const {
          'compra': ['Arroz 5kg', 'Feijão'],
        },
      );
      expect(byItem.map((t) => t.id), ['compra']);

      final sharedPartner = filterExtrato(
        transactions,
        data,
        const ExtratoFilter(person: 'partner', sharedOnly: true),
      );
      expect(sharedPartner.map((t) => t.id), ['compra']);

      final grouped = groupByDay(transactions);
      expect(grouped.keys.single, '2026-12-10');
    });
  });

  group('payload Fase 1', () {
    test(
      'splitPercent é a parte do parceiro e listas têm as chaves certas',
      () {
        final extra = TxExtra(
          transactionId: 'tx1',
          accountId: 'a',
          paidBy: 'partner',
          shared: true,
          splitPercentMe: 60,
          updatedAt: DateTime(2026, 12, 1),
        );
        final fields = txExtraSyncFields(
          extra,
          myUserId: 'me-id',
          partnerUserId: 'par-id',
        );
        expect(fields['splitPercent'], 40);
        expect(fields['splitType'], 'percent');
        expect(fields['paidByUserId'], 'par-id');

        final payload = buildNovoSyncPayload(
          NovoData(accounts: [account('a', 100)]),
          myUserId: 'me-id',
        );
        expect(
          payload.keys,
          containsAll([
            'accounts',
            'accountTransfers',
            'debts',
            'debtPayments',
            'investments',
            'investmentMovements',
            'coupleSettlements',
          ]),
        );
        expect(
          kNovoBackendSyncEnabled,
          isFalse,
          reason: 'só ligar depois do deploy da Fase 1',
        );
      },
    );

    test('modelos fazem round-trip JSON', () {
      final a = account('a', 123.45);
      expect(NovoAccount.fromJson(a.toJson()).initialBalance, 123.45);
      final extra = TxExtra(
        transactionId: 'tx1',
        shared: true,
        splitPercentMe: 70,
        updatedAt: DateTime(2026, 12, 1),
      );
      expect(TxExtra.fromJson(extra.toJson()).splitPercentPartner, 30);
    });
  });
}
