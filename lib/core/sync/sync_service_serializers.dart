part of 'sync_service.dart';

/// Item pendente/conflito reportado na ultima sincronizacao.
class SyncPendingIssue {
  const SyncPendingIssue({
    required this.entityType,
    required this.id,
    required this.reason,
  });

  final String entityType;
  final String id;
  final String reason;
}

/// Resultado de uma sincronizacao/restauracao com o servidor.
class SyncOutcome {
  const SyncOutcome({
    this.pushed = 0,
    this.pulled = 0,
    this.failed = 0,
    this.skipped = false,
    this.offline = false,
    this.message,
  });

  /// Registos enviados com sucesso.
  final int pushed;

  /// Registos recebidos do servidor.
  final int pulled;

  /// Registos que o servidor recusou.
  final int failed;

  /// A operacao nao foi executada (modo convidado ou base ja preenchida).
  final bool skipped;

  /// Sem ligacao ao servidor; os dados locais continuam validos.
  final bool offline;

  final String? message;

  bool get hasChanges => pushed > 0 || pulled > 0;

  String get summary {
    if (offline) return 'Sem ligacao ao servidor. Dados locais mantidos.';
    if (skipped && pulled == 0) return message ?? 'Nada para sincronizar.';
    if (failed > 0) {
      return 'Sincronizacao parcial: $pushed enviados, $pulled recebidos, '
          '$failed com erro.';
    }
    if (pulled > 0) {
      return 'Sincronizado: $pulled registos restaurados, $pushed enviados.';
    }
    return 'Sincronizado: $pushed registos enviados.';
  }
}

Map<String, dynamic> _categoryToJson(db.Category c) => {
      'id': c.id,
      'name': c.name,
      'color': c.color,
      'icon': c.icon,
      'isDefault': c.isDefault,
      'isExpenseDefault': c.isExpenseDefault,
      'sortOrder': c.sortOrder,
    };

Map<String, dynamic> _subcategoryToJson(db.Subcategory s) => {
      'id': s.id,
      'categoryId': s.categoryId,
      'name': s.name,
      'sortOrder': s.sortOrder,
    };

Map<String, dynamic> _creditCardToJson(db.CreditCard c) => {
      'id': c.id,
      'name': c.name,
      'color': c.color,
      'lastFourDigits': c.lastFourDigits,
      'brand': c.brand,
      'limitAmount': c.limitAmount,
      'closingDay': c.closingDay,
      'dueDay': c.dueDay,
      'isActive': c.isActive,
      'sortOrder': c.sortOrder,
    };

String _utcIso(DateTime date) => date.toUtc().toIso8601String();

String? _utcIsoOrNull(DateTime? date) => date?.toUtc().toIso8601String();

Map<String, dynamic> _transactionToJson(
  db.Transaction t, {
  String? baseUpdatedAtOverride,
}) =>
    {
      'id': t.id,
      'userId': t.userId,
      'amount': t.amount,
      'description': t.description,
      'date': _utcIso(t.date),
      'categoryId': t.categoryId,
      'subcategoryId': t.subcategoryId,
      'creditCardId': t.creditCardId,
      'paymentMethod': t.paymentMethod,
      'isExpense': t.isExpense,
      'isInstallment': t.isInstallment,
      'installmentNumber': t.installmentNumber,
      'totalInstallments': t.totalInstallments,
      'installmentGroupId': t.installmentGroupId,
      'isPaid': t.isPaid,
      'notes': t.notes,
      'ownerId': t.ownerId,
      'partnerSynced': t.partnerSynced,
      'reminderEnabled': t.reminderEnabled,
      'receiptId': t.receiptId,
      'tagId': t.tagId,
      'createdAt': _utcIso(t.createdAt),
      'updatedAt': _utcIso(t.updatedAt),
      'baseUpdatedAt': baseUpdatedAtOverride ?? _utcIso(t.updatedAt),
    };

Map<String, dynamic> _receiptToJson(
  db.Receipt r,
  List<db.ReceiptItem> items,
) =>
    {
      'id': r.id,
      'transactionId': r.transactionId,
      'establishmentName': r.establishmentName,
      'establishmentCnpj': r.establishmentCnpj,
      'issueDate': _utcIso(r.issueDate),
      'totalAmount': r.totalAmount,
      'subtotalAmount': r.subtotalAmount,
      'totalDiscount': r.totalDiscount,
      'discountAmount': r.discountAmount,
      'paymentMethod': r.paymentMethod,
      'accessKey': r.accessKey,
      'rawUrl': r.rawUrl,
      'createdAt': _utcIso(r.createdAt),
      'updatedAt': _utcIso(r.updatedAt ?? r.createdAt),
      'baseUpdatedAt': _utcIso(r.updatedAt ?? r.createdAt),
      'items': [
        for (final item in items)
          {
            'id': item.id,
            'receiptId': item.receiptId,
            'name': item.name,
            'code': item.code,
            'quantity': item.quantity,
            'unit': item.unit,
            'unitPrice': item.unitPrice,
            'grossTotal': item.grossTotal,
            'totalPrice': item.totalPrice,
            'discount': item.discount,
            'category': item.category,
            'sortOrder': item.sortOrder,
            'createdAt': _utcIsoOrNull(item.createdAt),
            'updatedAt': _utcIsoOrNull(item.updatedAt),
          },
      ],
    };

Map<String, dynamic> _recurringToJson(db.RecurringTransaction r) => {
      'id': r.id,
      'userId': r.userId,
      'description': r.description,
      'amount': r.amount,
      'type': r.type,
      'categoryId': r.categoryId,
      'subcategoryId': r.subcategoryId,
      'creditCardId': r.creditCardId,
      'frequency': r.frequency,
      'dayOfMonth': r.dayOfMonth,
      'startDate': _utcIso(r.startDate),
      'endDate': _utcIsoOrNull(r.endDate),
      'isActive': r.isActive,
      'nextDueDate': _utcIso(r.nextDueDate),
      'lastGeneratedAt': _utcIsoOrNull(r.lastGeneratedAt),
      'createdAt': _utcIso(r.createdAt),
    };

Map<String, dynamic> _planToJson(db.BudgetPlan p) => {
      'id': p.id,
      'userId': p.userId,
      'month': _utcIso(p.month),
      'scope': p.scope,
      'incomeMode': p.incomeMode,
      'manualIncome': p.manualIncome,
      'monthlyBudget': p.monthlyBudget,
      'categories': _decodeJson(p.categoriesJson, fallback: const []),
      'notifications': _decodeJson(p.notificationsJson, fallback: const {}),
      'createdAt': _utcIso(p.createdAt),
      'updatedAt': _utcIso(p.updatedAt),
      'baseUpdatedAt': _utcIso(p.updatedAt),
    };

Map<String, dynamic> _goalToJson(db.Goal g) => {
      'id': g.id,
      'name': g.name,
      'targetAmount': g.targetAmount,
      'savedAmount': g.savedAmount,
      'targetDate': _utcIsoOrNull(g.targetDate),
      'color': g.color,
      'isArchived': g.isArchived,
      'createdAt': _utcIso(g.createdAt),
      'updatedAt': _utcIso(g.updatedAt ?? g.createdAt),
      'baseUpdatedAt': _utcIso(g.updatedAt ?? g.createdAt),
    };

Map<String, dynamic> _tagToJson(db.Tag t) => {
      'id': t.id,
      'userId': t.userId,
      'name': t.name,
      'color': t.color,
      'icon': t.icon,
      'kind': t.kind,
      'startDate': _utcIsoOrNull(t.startDate),
      'endDate': _utcIsoOrNull(t.endDate),
      'isArchived': t.isArchived,
      'createdAt': _utcIso(t.createdAt),
      'updatedAt': _utcIso(t.updatedAt),
      'baseUpdatedAt': _utcIso(t.updatedAt),
    };

Map<String, dynamic> _appSettingToJson(db.AppSetting s) => {
      'key': s.key,
      'value': s.value,
    };

Map<String, dynamic> _budgetAlertToJson(db.BudgetAlert a) => {
      'id': a.id,
      'planId': a.planId,
      'categoryId': a.categoryId,
      'categoryName': a.categoryName,
      'scope': a.scope,
      'threshold': a.threshold,
      'spentAmount': a.spentAmount,
      'allocatedAmount': a.allocatedAmount,
      'triggeredAt': _utcIso(a.triggeredAt),
      'read': a.read,
      'dismissed': a.dismissed,
    };

double _toDouble(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

DateTime? _optionalDate(dynamic value) {
  if (value == null) return null;
  final parsed = DateTime.tryParse(value.toString());
  return parsed?.toLocal();
}

DateTime? _requiredDateLocal(dynamic value) {
  if (value == null) return null;
  final parsed = DateTime.tryParse(value.toString());
  return parsed?.toLocal();
}

/// Interpreta datas civis sem recuar um dia por causa do fuso.
///
/// O servidor envia `YYYY-MM-DD` ou uma meia-noite UTC
/// (`2026-12-20T00:00:00.000Z`). Nesses casos o dia civil e exatamente o que
/// veio no texto, independentemente do fuso local (UTC-3).
DateTime? _parseCalendarDateLocal(dynamic raw) {
  if (raw is String) {
    final text = raw.trim();
    final match = RegExp(
      r'^(\d{4})-(\d{2})-(\d{2})'
      r'(?:[T ]00:00:00(?:\.\d+)?(?:Z|[+-]00:?00?)?)?$',
    ).firstMatch(text);
    if (match != null) {
      final year = int.parse(match.group(1)!);
      final month = int.parse(match.group(2)!);
      final day = int.parse(match.group(3)!);
      return DateTime(year, month, day);
    }
  }
  return _requiredDateLocal(raw);
}

dynamic _decodeJson(String raw, {required dynamic fallback}) {
  if (raw.trim().isEmpty) return fallback;
  try {
    return jsonDecode(raw);
  } catch (_) {
    return fallback;
  }
}

String _jsonString(dynamic value, {required String fallback}) {
  if (value == null) return fallback;
  if (value is String) return value.trim().isEmpty ? fallback : value;
  return jsonEncode(value);
}
