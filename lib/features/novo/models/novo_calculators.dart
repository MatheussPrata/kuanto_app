/// Calculadoras puras do Kuanto Novo: saldo de conta, acerto do casal,
/// compromisso de dívidas, patrimônio e filtro do extrato.
///
/// Um lugar só para a regra financeira — Início, Extrato, Casal e Mais
/// consomem daqui. As regras espelham a spec da Fase 1 do backend
/// (ex.: saldo de conta ignora lançamento de cartão de crédito).
library;

import 'package:kuanto_app/features/transactions/models/transaction_models.dart';

import 'novo_models.dart';

/// Saldo de uma conta: inicial + lançamentos pagos vinculados (fora cartão
/// de crédito) + transferências + resgates − aportes.
double accountBalance(
  NovoAccount account,
  List<Transaction> transactions,
  NovoData data,
) {
  var balance = account.initialBalance;
  for (final tx in transactions) {
    if (!tx.isPaid) continue;
    if (tx.creditCardId != null && tx.creditCardId!.isNotEmpty) continue;
    if (data.txExtras[tx.id]?.accountId != account.id) continue;
    balance += tx.isExpense ? -tx.amount : tx.amount;
  }
  for (final t in data.transfers) {
    if (t.fromAccountId == account.id) balance -= t.amount;
    if (t.toAccountId == account.id) balance += t.amount;
  }
  for (final m in data.investmentMovements) {
    if (m.accountId != account.id) continue;
    balance -= m.amount; // aporte sai, resgate (negativo) volta
  }
  return balance;
}

double totalAccountsBalance(List<Transaction> transactions, NovoData data) =>
    data.activeAccounts.fold<double>(
      0,
      (sum, a) => sum + accountBalance(a, transactions, data),
    );

/// Receita, despesa e saldo de um mês (só lançamentos pagos).
({double income, double expense, double balance}) monthTotals(
  List<Transaction> transactions,
  DateTime month,
) {
  var income = 0.0;
  var expense = 0.0;
  for (final tx in transactions) {
    if (!tx.isPaid) continue;
    if (tx.date.year != month.year || tx.date.month != month.month) continue;
    if (tx.isExpense) {
      expense += tx.amount;
    } else {
      income += tx.amount;
    }
  }
  return (income: income, expense: expense, balance: income - expense);
}

class CoupleSettlementCalc {
  const CoupleSettlementCalc({
    required this.sharedTotal,
    required this.mePaid,
    required this.partnerPaid,
    required this.meShare,
    required this.partnerShare,
    required this.settledPartnerToMe,
    required this.settledMeToPartner,
  });

  final double sharedTotal;
  final double mePaid;
  final double partnerPaid;
  final double meShare;
  final double partnerShare;
  final double settledPartnerToMe;
  final double settledMeToPartner;

  /// Positivo: parceiro(a) me deve. Negativo: eu devo.
  double get netPartnerOwesMe =>
      (mePaid - meShare) - settledPartnerToMe + settledMeToPartner;
}

/// Acerto do mês: só despesas compartilhadas pagas entram.
CoupleSettlementCalc coupleSettlement(
  List<Transaction> transactions,
  NovoData data,
  DateTime month,
) {
  var sharedTotal = 0.0;
  var mePaid = 0.0;
  var partnerPaid = 0.0;
  var meShare = 0.0;
  for (final tx in transactions) {
    if (!tx.isExpense || !tx.isPaid) continue;
    if (tx.date.year != month.year || tx.date.month != month.month) continue;
    final extra = data.txExtras[tx.id];
    if (extra == null || !extra.shared) continue;
    sharedTotal += tx.amount;
    if (extra.paidBy == 'partner') {
      partnerPaid += tx.amount;
    } else {
      mePaid += tx.amount;
    }
    meShare += tx.amount * extra.splitPercentMe.clamp(0, 100) / 100;
  }
  final key = monthKeyOf(month);
  var settledPartnerToMe = 0.0;
  var settledMeToPartner = 0.0;
  for (final s in data.settlements) {
    if (s.month != key) continue;
    if (s.fromPerson == 'partner') {
      settledPartnerToMe += s.amount;
    } else {
      settledMeToPartner += s.amount;
    }
  }
  return CoupleSettlementCalc(
    sharedTotal: sharedTotal,
    mePaid: mePaid,
    partnerPaid: partnerPaid,
    meShare: meShare,
    partnerShare: sharedTotal - meShare,
    settledPartnerToMe: settledPartnerToMe,
    settledMeToPartner: settledMeToPartner,
  );
}

/// Compromisso mensal de dívidas nos próximos [months] meses.
List<({DateTime month, double total})> debtCommitment(
  List<NovoDebt> debts,
  DateTime from, {
  int months = 6,
}) {
  final result = <({DateTime month, double total})>[];
  for (var offset = 0; offset < months; offset++) {
    final month = DateTime(from.year, from.month + offset, 1);
    var total = 0.0;
    for (final debt in debts) {
      if (debt.isArchived || debt.isSettled) continue;
      if (offset >= debt.remainingInstallments) continue;
      final remainingAfterThis =
          debt.remainingAmount - debt.installmentAmount * offset;
      if (remainingAfterThis <= 0) continue;
      total += remainingAfterThis < debt.installmentAmount
          ? remainingAfterThis
          : debt.installmentAmount;
    }
    result.add((month: month, total: total));
  }
  return result;
}

/// Patrimônio líquido: contas + investimentos + cofres − dívidas
/// (mesma fórmula da Fase 1).
({double accounts, double investments, double vaults, double debts, double net})
patrimonio(
  List<Transaction> transactions,
  NovoData data, {
  double vaultsTotal = 0,
}) {
  final accounts = totalAccountsBalance(transactions, data);
  final investments = data.activeInvestments.fold<double>(
    0,
    (sum, i) => sum + i.currentAmount,
  );
  final debts = data.activeDebts.fold<double>(
    0,
    (sum, d) => sum + d.remainingAmount,
  );
  return (
    accounts: accounts,
    investments: investments,
    vaults: vaultsTotal,
    debts: debts,
    net: accounts + investments + vaultsTotal - debts,
  );
}

class ExtratoFilter {
  const ExtratoFilter({
    this.query = '',
    this.month,
    this.person,
    this.type,
    this.accountId,
    this.creditCardId,
    this.categoryId,
    this.sharedOnly = false,
  });

  final String query;
  final DateTime? month;

  /// me | partner | null
  final String? person;

  /// expense | income | null
  final String? type;
  final String? accountId;
  final String? creditCardId;
  final String? categoryId;
  final bool sharedOnly;
}

String normalizeSearch(String value) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  var out = value.toLowerCase();
  for (var i = 0; i < from.length; i++) {
    out = out.replaceAll(from[i], to[i]);
  }
  return out.trim();
}

/// Filtros do extrato. [receiptItemNames] permite buscar item de compra.
List<Transaction> filterExtrato(
  List<Transaction> transactions,
  NovoData data,
  ExtratoFilter filter, {
  Map<String, List<String>> receiptItemNames = const {},
  Map<String, String> categoryNames = const {},
}) {
  final q = normalizeSearch(filter.query);
  return transactions.where((tx) {
    final extra = data.txExtras[tx.id];
    if (filter.month != null &&
        (tx.date.year != filter.month!.year ||
            tx.date.month != filter.month!.month)) {
      return false;
    }
    if (filter.type == 'expense' && !tx.isExpense) return false;
    if (filter.type == 'income' && tx.isExpense) return false;
    if (filter.person != null && (extra?.paidBy ?? 'me') != filter.person) {
      return false;
    }
    if (filter.sharedOnly && !(extra?.shared ?? false)) return false;
    if (filter.accountId != null && extra?.accountId != filter.accountId) {
      return false;
    }
    if (filter.creditCardId != null && tx.creditCardId != filter.creditCardId) {
      return false;
    }
    if (filter.categoryId != null && tx.categoryId != filter.categoryId) {
      return false;
    }
    if (q.isNotEmpty) {
      final haystack = normalizeSearch(
        [
          tx.description,
          tx.notes ?? '',
          tx.paymentMethod,
          categoryNames[tx.categoryId] ?? '',
          ...(receiptItemNames[tx.id] ?? const []),
        ].join(' '),
      );
      if (!haystack.contains(q)) return false;
    }
    return true;
  }).toList()..sort((a, b) => b.date.compareTo(a.date));
}

/// Agrupa por dia (yyyy-MM-dd), mais recente primeiro.
Map<String, List<Transaction>> groupByDay(List<Transaction> transactions) {
  final map = <String, List<Transaction>>{};
  for (final tx in transactions) {
    final key =
        '${tx.date.year}-${tx.date.month.toString().padLeft(2, '0')}-${tx.date.day.toString().padLeft(2, '0')}';
    map.putIfAbsent(key, () => []).add(tx);
  }
  final keys = map.keys.toList()..sort((a, b) => b.compareTo(a));
  return {for (final k in keys) k: map[k]!};
}
