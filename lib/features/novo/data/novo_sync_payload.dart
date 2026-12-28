/// Payload de sync da camada nova no formato da Fase 1 do backend.
///
/// A Fase 1 (branch `fase1-kuanto-novo-backend`) aceita no POST /api/sync as
/// listas opcionais `accounts`, `accountTransfers`, `debts`, `debtPayments`,
/// `investments`, `investmentMovements` e `coupleSettlements`, além dos
/// campos `accountId`, `paidByUserId`, `isShared`, `splitType` e
/// `splitPercent` (parte do PARCEIRO) nas transações.
///
/// Enquanto esse backend não estiver implantado, o app NÃO envia estas
/// chaves (o servidor atual poderia recusar o payload inteiro e travar o
/// sync dos lançamentos). A camada nova viaja nas chaves `novo_*_v1` de
/// appSettings. Ao implantar a Fase 1: ligar [kNovoBackendSyncEnabled],
/// enviar este payload junto no push e ler as listas no pull, migrando os
/// dados locais uma vez. Ver docs/kuanto-novo-contrato-fase1.md.
library;

import 'package:kuanto_app/features/novo/models/novo_models.dart';

/// Ligar só depois do deploy da Fase 1 (com backup e smoke do app antigo).
const bool kNovoBackendSyncEnabled = false;

String _investmentKind(String type) => switch (type) {
  'CDB' => 'cdb',
  'Tesouro' => 'tesouro',
  'FII' => 'fii',
  'Ações' => 'stock',
  'Cripto' => 'crypto',
  'Poupança' => 'savings',
  _ => 'other',
};

/// Monta as listas novas do payload de sync a partir dos dados locais.
/// [myUserId] e [partnerUserId] resolvem quem pagou/acerto para UUIDs.
Map<String, dynamic> buildNovoSyncPayload(
  NovoData data, {
  required String myUserId,
  String? partnerUserId,
}) {
  String userIdOf(String person) =>
      person == 'partner' ? (partnerUserId ?? myUserId) : myUserId;

  return {
    'accounts': [
      for (final a in data.accounts)
        {
          'id': a.id,
          'name': a.name,
          'kind': a.type,
          'color': a.color,
          'icon': a.icon,
          'initialBalance': a.initialBalance,
          'isArchived': a.isArchived,
          'createdAt': a.createdAt.toIso8601String(),
          'updatedAt': a.updatedAt.toIso8601String(),
        },
    ],
    'accountTransfers': [
      for (final t in data.transfers)
        {
          'id': t.id,
          'fromAccountId': t.fromAccountId,
          'toAccountId': t.toAccountId,
          'amount': t.amount,
          'date': t.date.toIso8601String(),
          'description': t.description,
          'createdAt': t.createdAt.toIso8601String(),
          'updatedAt': t.updatedAt.toIso8601String(),
        },
    ],
    'debts': [
      for (final d in data.debts)
        {
          'id': d.id,
          'name': d.name,
          'creditor': d.creditor,
          'kind': 'other',
          'originalAmount': d.totalAmount,
          'balanceAmount': d.remainingAmount,
          'installmentAmount': d.installmentAmount,
          'totalInstallments': d.totalInstallments,
          'paidInstallments': d.paidInstallments,
          'dueDay': d.dueDay,
          'nextDueDate': d.nextDueDate(DateTime.now()).toIso8601String(),
          'isArchived': d.isArchived,
          'createdAt': d.createdAt.toIso8601String(),
          'updatedAt': d.updatedAt.toIso8601String(),
        },
    ],
    'debtPayments': [
      for (final d in data.debts)
        for (final p in d.payments)
          {
            'id': '${d.id}-pay-${p.installmentNumber}',
            'debtId': d.id,
            'amount': p.amount,
            'date': p.date.toIso8601String(),
            'transactionId': p.transactionId,
          },
    ],
    'investments': [
      for (final i in data.investments)
        {
          'id': i.id,
          'name': i.name,
          'kind': _investmentKind(i.type),
          'currentAmount': i.currentAmount,
          'investedAmount': i.currentAmount,
          'isArchived': i.isArchived,
          'createdAt': i.createdAt.toIso8601String(),
          'updatedAt': i.updatedAt.toIso8601String(),
        },
    ],
    'investmentMovements': [
      for (final m in data.investmentMovements)
        {
          'id': m.id,
          'investmentId': m.investmentId,
          'movementType': m.amount >= 0 ? 'contribution' : 'redemption',
          'amount': m.amount.abs(),
          'date': m.date.toIso8601String(),
          'accountId': m.accountId,
          'note': m.description,
          'createdAt': m.createdAt.toIso8601String(),
          'updatedAt': m.updatedAt.toIso8601String(),
        },
    ],
    'coupleSettlements': [
      for (final s in data.settlements)
        {
          'id': s.id,
          'fromUserId': userIdOf(s.fromPerson),
          'toUserId': userIdOf(s.toPerson),
          'amount': s.amount,
          'month': '${s.month}-01',
          'date': s.date.toIso8601String(),
          'note': s.note,
          'createdAt': s.createdAt.toIso8601String(),
          'updatedAt': s.updatedAt.toIso8601String(),
        },
    ],
  };
}

/// Campos novos de uma transação no formato da Fase 1.
/// `splitPercent` lá é a parte do parceiro; aqui guardamos a minha.
Map<String, dynamic> txExtraSyncFields(
  TxExtra extra, {
  required String myUserId,
  String? partnerUserId,
}) {
  return {
    'accountId': extra.accountId,
    'paidByUserId': extra.paidBy == 'partner'
        ? (partnerUserId ?? myUserId)
        : myUserId,
    'isShared': extra.shared,
    'splitType': !extra.shared
        ? 'none'
        : (extra.splitPercentMe == 50 ? 'equal' : 'percent'),
    'splitPercent': extra.shared ? extra.splitPercentPartner : null,
  };
}
