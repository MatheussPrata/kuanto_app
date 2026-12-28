/// Modelos da camada nova do Kuanto Novo (Fase 2).
///
/// Contas, transferências, dívidas, investimentos, acertos do casal e extras
/// de lançamento (conta/quem pagou/divisão) ainda não têm tabela própria no
/// backend implantado (Fase 1 em paralelo, spec `/api/finance`). Vivem aqui
/// como modelos Dart puros, persistidos offline em JSON versionado (ver
/// `novo_repository.dart`), com contrato em
/// `docs/kuanto-novo-contrato-fase1.md`.
///
/// Receita/despesa continuam em `transactions` (sync real, visível no app
/// antigo). Transferência fica só nesta camada para não poluir
/// receita/despesa do app antigo — igual à spec da Fase 1.
library;

double _d(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;
int _i(dynamic v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
bool _b(dynamic v) => v == true;
String _s(dynamic v) => v?.toString() ?? '';
DateTime _date(dynamic v) =>
    DateTime.tryParse('${v ?? ''}')?.toLocal() ?? DateTime.now();
DateTime? _dateOrNull(dynamic v) =>
    v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// Conta bancária / carteira. `type` segue o CHECK da Fase 1:
/// checking | savings | wallet | other.
class NovoAccount {
  const NovoAccount({
    required this.id,
    required this.name,
    this.type = 'checking',
    this.initialBalance = 0,
    this.color = 0xFF2563EB,
    this.icon = 'account_balance',
    this.owner = 'me',
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String type;
  final double initialBalance;
  final int color;
  final String icon;

  /// me | partner | shared
  final String owner;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get typeLabel => switch (type) {
    'savings' => 'Poupança',
    'wallet' => 'Carteira / dinheiro',
    'other' => 'Outra',
    _ => 'Conta corrente',
  };

  NovoAccount copyWith({
    String? name,
    String? type,
    double? initialBalance,
    int? color,
    String? owner,
    bool? isArchived,
    DateTime? updatedAt,
  }) => NovoAccount(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    initialBalance: initialBalance ?? this.initialBalance,
    color: color ?? this.color,
    icon: icon,
    owner: owner ?? this.owner,
    isArchived: isArchived ?? this.isArchived,
    createdAt: createdAt,
    updatedAt: updatedAt ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'initialBalance': initialBalance,
    'color': color,
    'icon': icon,
    'owner': owner,
    'isArchived': isArchived,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NovoAccount.fromJson(Map<String, dynamic> j) => NovoAccount(
    id: _s(j['id']),
    name: _s(j['name']),
    type: _s(j['type']).isEmpty ? 'checking' : _s(j['type']),
    initialBalance: _d(j['initialBalance']),
    color: _i(j['color']) == 0 ? 0xFF2563EB : _i(j['color']),
    icon: _s(j['icon']).isEmpty ? 'account_balance' : _s(j['icon']),
    owner: _s(j['owner']).isEmpty ? 'me' : _s(j['owner']),
    isArchived: _b(j['isArchived']),
    createdAt: _date(j['createdAt']),
    updatedAt: _date(j['updatedAt']),
  );
}

/// Transferência entre contas (não é receita nem despesa).
class NovoTransfer {
  const NovoTransfer({
    required this.id,
    required this.fromAccountId,
    required this.toAccountId,
    required this.amount,
    required this.date,
    this.description = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String fromAccountId;
  final String toAccountId;
  final double amount;
  final DateTime date;
  final String description;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'fromAccountId': fromAccountId,
    'toAccountId': toAccountId,
    'amount': amount,
    'date': date.toIso8601String(),
    'description': description,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NovoTransfer.fromJson(Map<String, dynamic> j) => NovoTransfer(
    id: _s(j['id']),
    fromAccountId: _s(j['fromAccountId']),
    toAccountId: _s(j['toAccountId']),
    amount: _d(j['amount']),
    date: _date(j['date']),
    description: _s(j['description']),
    createdAt: _date(j['createdAt']),
    updatedAt: _date(j['updatedAt']),
  );
}

/// Pagamento de parcela de dívida. Guarda o id da despesa real gerada para
/// não dessincronizar se ela for editada/excluída no app antigo.
class NovoDebtPayment {
  const NovoDebtPayment({
    required this.amount,
    required this.date,
    required this.installmentNumber,
    this.transactionId,
  });

  final double amount;
  final DateTime date;
  final int installmentNumber;
  final String? transactionId;

  Map<String, dynamic> toJson() => {
    'amount': amount,
    'date': date.toIso8601String(),
    'installmentNumber': installmentNumber,
    'transactionId': transactionId,
  };

  factory NovoDebtPayment.fromJson(Map<String, dynamic> j) => NovoDebtPayment(
    amount: _d(j['amount']),
    date: _date(j['date']),
    installmentNumber: _i(j['installmentNumber']),
    transactionId: _s(j['transactionId']).isEmpty
        ? null
        : _s(j['transactionId']),
  );
}

/// Dívida / financiamento parcelado.
class NovoDebt {
  const NovoDebt({
    required this.id,
    required this.name,
    this.creditor = '',
    required this.totalAmount,
    required this.installmentAmount,
    required this.totalInstallments,
    this.paidInstallments = 0,
    this.dueDay = 10,
    this.payments = const [],
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String creditor;
  final double totalAmount;
  final double installmentAmount;
  final int totalInstallments;
  final int paidInstallments;
  final int dueDay;
  final List<NovoDebtPayment> payments;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  double get paidAmount => payments.fold<double>(0, (s, p) => s + p.amount);

  double get remainingAmount {
    // Parcelas pagas antes de usar o app nao estao em [payments]; elas
    // continuam contando pelo valor da parcela.
    final prePaidCount = paidInstallments - payments.length;
    final prePaidAmount =
        (prePaidCount > 0 ? prePaidCount : 0) * installmentAmount;
    final remaining = totalAmount - prePaidAmount - paidAmount;
    return remaining < 0 ? 0 : remaining;
  }

  int get remainingInstallments {
    final r = totalInstallments - paidInstallments;
    return r < 0 ? 0 : r;
  }

  bool get isSettled => remainingInstallments <= 0 || remainingAmount <= 0.005;

  DateTime nextDueDate(DateTime from) {
    DateTime candidate(int year, int month) {
      final lastDay = DateTime(year, month + 1, 0).day;
      return DateTime(year, month, dueDay > lastDay ? lastDay : dueDay);
    }

    final thisMonth = candidate(from.year, from.month);
    final today = DateTime(from.year, from.month, from.day);
    return thisMonth.isBefore(today)
        ? candidate(from.year, from.month + 1)
        : thisMonth;
  }

  NovoDebt copyWith({
    String? name,
    String? creditor,
    double? totalAmount,
    double? installmentAmount,
    int? totalInstallments,
    int? paidInstallments,
    int? dueDay,
    List<NovoDebtPayment>? payments,
    bool? isArchived,
    DateTime? updatedAt,
  }) => NovoDebt(
    id: id,
    name: name ?? this.name,
    creditor: creditor ?? this.creditor,
    totalAmount: totalAmount ?? this.totalAmount,
    installmentAmount: installmentAmount ?? this.installmentAmount,
    totalInstallments: totalInstallments ?? this.totalInstallments,
    paidInstallments: paidInstallments ?? this.paidInstallments,
    dueDay: dueDay ?? this.dueDay,
    payments: payments ?? this.payments,
    isArchived: isArchived ?? this.isArchived,
    createdAt: createdAt,
    updatedAt: updatedAt ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'creditor': creditor,
    'totalAmount': totalAmount,
    'installmentAmount': installmentAmount,
    'totalInstallments': totalInstallments,
    'paidInstallments': paidInstallments,
    'dueDay': dueDay,
    'payments': [for (final p in payments) p.toJson()],
    'isArchived': isArchived,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NovoDebt.fromJson(Map<String, dynamic> j) => NovoDebt(
    id: _s(j['id']),
    name: _s(j['name']),
    creditor: _s(j['creditor']),
    totalAmount: _d(j['totalAmount']),
    installmentAmount: _d(j['installmentAmount']),
    totalInstallments: _i(j['totalInstallments']),
    paidInstallments: _i(j['paidInstallments']),
    dueDay: _i(j['dueDay']) == 0 ? 10 : _i(j['dueDay']),
    payments: [
      for (final p in (j['payments'] as List? ?? const []))
        if (p is Map) NovoDebtPayment.fromJson(Map<String, dynamic>.from(p)),
    ],
    isArchived: _b(j['isArchived']),
    createdAt: _date(j['createdAt']),
    updatedAt: _date(j['updatedAt']),
  );
}

/// Investimento (sem gráfico de evolução — fora do escopo aprovado).
class NovoInvestment {
  const NovoInvestment({
    required this.id,
    required this.name,
    this.type = 'CDB',
    this.currentAmount = 0,
    this.accountId,
    this.isArchived = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String type;
  final double currentAmount;
  final String? accountId;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  NovoInvestment copyWith({
    String? name,
    String? type,
    double? currentAmount,
    String? accountId,
    bool? isArchived,
    DateTime? updatedAt,
  }) => NovoInvestment(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    currentAmount: currentAmount ?? this.currentAmount,
    accountId: accountId ?? this.accountId,
    isArchived: isArchived ?? this.isArchived,
    createdAt: createdAt,
    updatedAt: updatedAt ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'currentAmount': currentAmount,
    'accountId': accountId,
    'isArchived': isArchived,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NovoInvestment.fromJson(Map<String, dynamic> j) => NovoInvestment(
    id: _s(j['id']),
    name: _s(j['name']),
    type: _s(j['type']).isEmpty ? 'CDB' : _s(j['type']),
    currentAmount: _d(j['currentAmount']),
    accountId: _s(j['accountId']).isEmpty ? null : _s(j['accountId']),
    isArchived: _b(j['isArchived']),
    createdAt: _date(j['createdAt']),
    updatedAt: _date(j['updatedAt']),
  );
}

/// Aporte (amount > 0) ou resgate (amount < 0).
class NovoInvestmentMovement {
  const NovoInvestmentMovement({
    required this.id,
    required this.investmentId,
    this.accountId,
    required this.amount,
    required this.date,
    this.description = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String investmentId;
  final String? accountId;
  final double amount;
  final DateTime date;
  final String description;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'investmentId': investmentId,
    'accountId': accountId,
    'amount': amount,
    'date': date.toIso8601String(),
    'description': description,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NovoInvestmentMovement.fromJson(Map<String, dynamic> j) =>
      NovoInvestmentMovement(
        id: _s(j['id']),
        investmentId: _s(j['investmentId']),
        accountId: _s(j['accountId']).isEmpty ? null : _s(j['accountId']),
        amount: _d(j['amount']),
        date: _date(j['date']),
        description: _s(j['description']),
        createdAt: _date(j['createdAt']),
        updatedAt: _date(j['updatedAt']),
      );
}

/// Acerto registrado entre o casal num mês (`month` = 'yyyy-MM').
class NovoSettlement {
  const NovoSettlement({
    required this.id,
    required this.month,
    required this.fromPerson,
    required this.toPerson,
    required this.amount,
    required this.date,
    this.note = '',
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String month;

  /// me | partner
  final String fromPerson;
  final String toPerson;
  final double amount;
  final DateTime date;
  final String note;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'month': month,
    'fromPerson': fromPerson,
    'toPerson': toPerson,
    'amount': amount,
    'date': date.toIso8601String(),
    'note': note,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NovoSettlement.fromJson(Map<String, dynamic> j) => NovoSettlement(
    id: _s(j['id']),
    month: _s(j['month']),
    fromPerson: _s(j['fromPerson']).isEmpty ? 'partner' : _s(j['fromPerson']),
    toPerson: _s(j['toPerson']).isEmpty ? 'me' : _s(j['toPerson']),
    amount: _d(j['amount']),
    date: _date(j['date']),
    note: _s(j['note']),
    createdAt: _date(j['createdAt']),
    updatedAt: _date(j['updatedAt']),
  );
}

/// Extras de um lançamento real: conta, quem pagou e divisão do casal.
/// Sem extra = individual, pago por mim, sem conta (app antigo/MCP).
///
/// Atenção ao contrato da Fase 1: lá `splitPercent` é a parte do PARCEIRO;
/// aqui [splitPercentMe] é a minha parte. Conversão: parceiro = 100 − minha.
class TxExtra {
  const TxExtra({
    required this.transactionId,
    this.accountId,
    this.paidBy = 'me',
    this.shared = false,
    this.splitPercentMe = 50,
    required this.updatedAt,
  });

  final String transactionId;
  final String? accountId;

  /// me | partner
  final String paidBy;
  final bool shared;
  final double splitPercentMe;
  final DateTime updatedAt;

  double get splitPercentPartner => 100 - splitPercentMe;

  Map<String, dynamic> toJson() => {
    'id': transactionId,
    'transactionId': transactionId,
    'accountId': accountId,
    'paidBy': paidBy,
    'shared': shared,
    'splitPercentMe': splitPercentMe,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory TxExtra.fromJson(Map<String, dynamic> j) => TxExtra(
    transactionId: _s(j['transactionId']).isEmpty
        ? _s(j['id'])
        : _s(j['transactionId']),
    accountId: _s(j['accountId']).isEmpty ? null : _s(j['accountId']),
    paidBy: _s(j['paidBy']).isEmpty ? 'me' : _s(j['paidBy']),
    shared: _b(j['shared']),
    splitPercentMe: j['splitPercentMe'] == null ? 50 : _d(j['splitPercentMe']),
    updatedAt: _date(j['updatedAt']),
  );
}

/// Perfil do casal (nomes e divisão padrão).
class CoupleProfile {
  const CoupleProfile({
    this.meName = 'Eu',
    this.partnerName = 'Parceiro(a)',
    this.defaultSplitPercentMe = 50,
    this.updatedAt,
  });

  final String meName;
  final String partnerName;
  final double defaultSplitPercentMe;
  final DateTime? updatedAt;

  String nameOf(String person) => person == 'partner' ? partnerName : meName;

  CoupleProfile copyWith({
    String? meName,
    String? partnerName,
    double? defaultSplitPercentMe,
  }) => CoupleProfile(
    meName: meName ?? this.meName,
    partnerName: partnerName ?? this.partnerName,
    defaultSplitPercentMe: defaultSplitPercentMe ?? this.defaultSplitPercentMe,
    updatedAt: DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'meName': meName,
    'partnerName': partnerName,
    'defaultSplitPercentMe': defaultSplitPercentMe,
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory CoupleProfile.fromJson(Map<String, dynamic> j) => CoupleProfile(
    meName: _s(j['meName']).isEmpty ? 'Eu' : _s(j['meName']),
    partnerName: _s(j['partnerName']).isEmpty
        ? 'Parceiro(a)'
        : _s(j['partnerName']),
    defaultSplitPercentMe: j['defaultSplitPercentMe'] == null
        ? 50
        : _d(j['defaultSplitPercentMe']),
    updatedAt: _dateOrNull(j['updatedAt']),
  );
}

/// Tudo da camada nova, já carregado.
class NovoData {
  const NovoData({
    this.accounts = const [],
    this.transfers = const [],
    this.debts = const [],
    this.investments = const [],
    this.investmentMovements = const [],
    this.settlements = const [],
    this.txExtras = const {},
    this.couple = const CoupleProfile(),
  });

  final List<NovoAccount> accounts;
  final List<NovoTransfer> transfers;
  final List<NovoDebt> debts;
  final List<NovoInvestment> investments;
  final List<NovoInvestmentMovement> investmentMovements;
  final List<NovoSettlement> settlements;
  final Map<String, TxExtra> txExtras;
  final CoupleProfile couple;

  List<NovoAccount> get activeAccounts =>
      accounts.where((a) => !a.isArchived).toList();
  List<NovoDebt> get activeDebts => debts.where((d) => !d.isArchived).toList();
  List<NovoInvestment> get activeInvestments =>
      investments.where((i) => !i.isArchived).toList();

  NovoAccount? accountById(String? id) {
    if (id == null) return null;
    for (final a in accounts) {
      if (a.id == id) return a;
    }
    return null;
  }
}

String monthKeyOf(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';
