import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart'
    show BooleanExpressionOperators, OrderingTerm, Value, countAll;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/storage/secure_storage_config.dart';
import 'package:kuanto_app/features/transactions/services/transaction_reminder_service.dart';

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

/// Envio (push) e restauracao (pull) dos dados do utilizador.
///
/// Fonte da verdade continua a ser o SQLite local — o servidor existe para
/// sobreviver a uma desinstalacao ou a um aparelho novo.
class SyncService {
  static final SyncService _instance = SyncService._internal();

  /// Singleton used by every repository so the [_runningPush] /
  /// [_runningPull] locks are shared across the whole app.
  ///
  /// When explicit dependencies are provided a fresh instance is created
  /// instead (tests inject a fake [DioClient]/[db.AppDatabase]/storage).
  factory SyncService({
    DioClient? dioClient,
    db.AppDatabase? database,
    FlutterSecureStorage? storage,
  }) {
    if (dioClient != null || database != null || storage != null) {
      return SyncService._withDependencies(
        dioClient: dioClient,
        database: database,
        storage: storage,
      );
    }
    return _instance;
  }

  static SyncService get instance => _instance;

  SyncService._internal()
      : _dioClient = DioClient(),
        _db = db.AppDatabase(),
        _storage = SecureStorageConfig.create();

  SyncService._withDependencies({
    DioClient? dioClient,
    db.AppDatabase? database,
    FlutterSecureStorage? storage,
  })  : _dioClient = dioClient ?? DioClient(),
        _db = database ?? db.AppDatabase(),
        _storage = storage ?? SecureStorageConfig.create();

  /// Closes the in-flight locks. Exists only to keep the public surface
  /// explicit for tests that construct their own instance.
  SyncService.forTesting({
    DioClient? dioClient,
    db.AppDatabase? database,
    FlutterSecureStorage? storage,
  })  : _dioClient = dioClient ?? DioClient(),
        _db = database ?? db.AppDatabase(),
        _storage = storage ?? SecureStorageConfig.create();

  final DioClient _dioClient;
  final db.AppDatabase _db;
  final FlutterSecureStorage _storage;
  final Uuid _uuid = const Uuid();

  /// Evita dois envios simultaneos (varias telas pedem sync ao mesmo tempo).
  Future<SyncOutcome>? _runningPush;

  /// Evita dois pulls simultaneos (abertura + evento SSE + resumed).
  Future<SyncOutcome>? _runningPull;

  /// Marca que um pull foi pedido enquanto outro ainda estava em curso.
  ///
  /// Assim um evento SSE que chegue durante um pull nao e descartado: o pull
  /// em curso e repetido uma vez terminado.
  bool _pendingPull = false;

  /// Ultimos conflitos/falhas reportados por um push.
  List<SyncPendingIssue> _lastIssues = const [];

  List<SyncPendingIssue> get lastIssues => List.unmodifiable(_lastIssues);

  String _cursorKey(String userId) => 'sync_last_pull_$userId';

  Future<String?> _readCursor(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = prefs.getString(_cursorKey(userId));
      return (value != null && value.isNotEmpty) ? value : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCursor(String userId, String? serverTime) async {
    if (serverTime == null || serverTime.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cursorKey(userId), serverTime);
    } catch (_) {}
  }

  // ------------------------------------------------------------------ status

  Future<bool> isGuestMode() async {
    try {
      return await _storage.read(key: StorageKeys.isGuestMode) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<String> currentUserId() async {
    try {
      return await _storage.read(key: StorageKeys.userId) ?? 'local';
    } catch (_) {
      return 'local';
    }
  }

  Future<int> localTransactionCount() async {
    final count = countAll();
    final query = _db.selectOnly(_db.transactions)..addColumns([count]);
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  // -------------------------------------------------------------------- push

  /// Envia tudo o que esta pendente: eliminacoes, categorias, subcategorias,
  /// transacoes, recorrentes e planos de orcamento.
  ///
  /// Chamadas concorrentes reaproveitam o envio em curso, evitando duplicar
  /// requisicoes a cada tela aberta.
  Future<SyncOutcome> push() {
    final running = _runningPush;
    if (running != null) return running;

    final future = _pushOnce();
    _runningPush = future;
    return future.whenComplete(() => _runningPush = null);
  }

  Future<SyncOutcome> _pushOnce() async {
    if (await isGuestMode()) {
      return const SyncOutcome(skipped: true, message: 'Modo convidado.');
    }

    var pushed = 0;
    var failed = 0;

    pushed += await _pushDeletions();

    final payload = <String, dynamic>{};

    final categories = await _db.select(_db.categories).get();
    final unsyncedCategories =
        categories.where((c) => !c.isSynced).toList(growable: false);
    if (unsyncedCategories.isNotEmpty) {
      payload['categories'] = [
        for (final c in unsyncedCategories)
          {
            'id': c.id,
            'name': c.name,
            'color': c.color,
            'icon': c.icon,
            'isDefault': c.isDefault,
            'isExpenseDefault': c.isExpenseDefault,
            'sortOrder': c.sortOrder,
          }
      ];
    }

    final subcategories = await _db.select(_db.subcategories).get();
    final unsyncedSubcategories =
        subcategories.where((s) => !s.isSynced).toList(growable: false);
    if (unsyncedSubcategories.isNotEmpty) {
      payload['subcategories'] = [
        for (final s in unsyncedSubcategories)
          {
            'id': s.id,
            'categoryId': s.categoryId,
            'name': s.name,
            'sortOrder': s.sortOrder,
          }
      ];
    }

    final creditCards = await _db.select(_db.creditCards).get();
    final unsyncedCreditCards = creditCards
        .where((c) => !c.isSynced && !c.partnerSynced)
        .toList(growable: false);
    if (unsyncedCreditCards.isNotEmpty) {
      payload['creditCards'] = [
        for (final c in unsyncedCreditCards)
          {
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
          }
      ];
    }

    final transactions = await (_db.select(_db.transactions)
          ..where((t) =>
              t.isSynced.equals(false) & t.partnerSynced.equals(false)))
        .get();
    if (transactions.isNotEmpty) {
      payload['transactions'] = [
        for (final t in transactions) _transactionToJson(t)
      ];
    }

    final recurring = await (_db.select(_db.recurringTransactions)
          ..where((r) => r.isSynced.equals(false)))
        .get();
    if (recurring.isNotEmpty) {
      payload['recurringTransactions'] = [
        for (final r in recurring) _recurringToJson(r)
      ];
    }

    final plans = await (_db.select(_db.budgetPlans)
          ..where((p) => p.isSynced.equals(false)))
        .get();
    if (plans.isNotEmpty) {
      payload['budgetPlans'] = [for (final p in plans) _planToJson(p)];
    }

    final unsyncedReceipts = await (_db.select(_db.receipts)
          ..where((r) => r.isSynced.equals(false)))
        .get();
    if (unsyncedReceipts.isNotEmpty) {
      final serializedReceipts = <Map<String, dynamic>>[];
      for (final r in unsyncedReceipts) {
        final items = await (_db.select(_db.receiptItems)
              ..where((i) => i.receiptId.equals(r.id))
              ..orderBy([(i) => OrderingTerm.asc(i.sortOrder)]))
            .get();
        serializedReceipts.add(_receiptToJson(r, items));
      }
      payload['receipts'] = serializedReceipts;
    }

    final unsyncedGoals = await (_db.select(_db.goals)
          ..where((g) => g.isSynced.equals(false)))
        .get();
    if (unsyncedGoals.isNotEmpty) {
      payload['goals'] = [for (final g in unsyncedGoals) _goalToJson(g)];
    }

    final unsyncedTags = await (_db.select(_db.tags)
          ..where((t) => t.isSynced.equals(false)))
        .get();
    if (unsyncedTags.isNotEmpty) {
      payload['tags'] = [for (final t in unsyncedTags) _tagToJson(t)];
    }

    final unsyncedSettings = await (_db.select(_db.appSettings)
          ..where((s) => s.isSynced.equals(false)))
        .get();
    if (unsyncedSettings.isNotEmpty) {
      payload['appSettings'] = [
        for (final s in unsyncedSettings) _appSettingToJson(s)
      ];
    }

    final unsyncedAlerts = await (_db.select(_db.budgetAlerts)
          ..where((a) => a.isSynced.equals(false)))
        .get();
    if (unsyncedAlerts.isNotEmpty) {
      payload['budgetAlerts'] = [
        for (final a in unsyncedAlerts) _budgetAlertToJson(a)
      ];
    }

    if (payload.isEmpty) {
      return SyncOutcome(pushed: pushed, failed: failed);
    }

    try {
      final response = await _dioClient.dio.post(
        ApiEndpoints.sync,
        data: payload,
      );
      if (response.statusCode != 200 && response.statusCode != 201) {
        return SyncOutcome(
          pushed: pushed,
          failed: payload.values
              .where((section) => section is List)
              .fold<int>(0, (sum, section) => sum + (section as List).length),
          message: 'O servidor recusou a sincronizacao.',
        );
      }

      final data = response.data is Map ? response.data['data'] : null;
      final failedIds = <String>{
        if (data is Map && data['failedIds'] is List)
          for (final id in data['failedIds'] as List) id.toString()
      };

      final issues = <SyncPendingIssue>[
        if (data is Map && data['failedIds'] is List)
          for (final id in data['failedIds'] as List)
            SyncPendingIssue(
              entityType: 'unknown',
              id: id.toString(),
              reason: 'rejected_by_server',
            ),
        if (data is Map && data['conflicts'] is List)
          for (final item in data['conflicts'] as List)
            if (item is Map)
              SyncPendingIssue(
                entityType: item['entityType']?.toString() ?? 'unknown',
                id: item['id']?.toString() ?? '',
                reason: item['reason']?.toString() ?? 'conflict',
              ),
      ];
      for (final issue in issues) {
        if (issue.id.isNotEmpty) failedIds.add(issue.id);
      }
      _lastIssues = issues;

      await _markCategoriesSynced(unsyncedCategories, failedIds);
      await _markSubcategoriesSynced(unsyncedSubcategories, failedIds);
      await _markCreditCardsSynced(unsyncedCreditCards, failedIds);
      await _markTransactionsSynced(transactions, failedIds);
      await _markRecurringSynced(recurring, failedIds);
      await _markPlansSynced(plans, failedIds);
      await _markReceiptsSynced(unsyncedReceipts, failedIds);
      await _markGoalsSynced(unsyncedGoals, failedIds);
      await _markTagsSynced(unsyncedTags, failedIds);
      await _markAppSettingsSynced(unsyncedSettings, failedIds);
      await _markBudgetAlertsSynced(unsyncedAlerts, failedIds);

      final sent = [
        ...unsyncedCategories.map((c) => c.id),
        ...unsyncedSubcategories.map((s) => s.id),
        ...unsyncedCreditCards.map((c) => c.id),
        ...transactions.map((t) => t.id),
        ...recurring.map((r) => r.id),
        ...plans.map((p) => p.id),
        ...unsyncedReceipts.map((r) => r.id),
        ...unsyncedGoals.map((g) => g.id),
        ...unsyncedTags.map((t) => t.id),
        ...unsyncedSettings.map((s) => s.key),
        ...unsyncedAlerts.map((a) => a.id),
      ];
      final rejected = sent.where(failedIds.contains).length;
      final extraConflicts = issues
          .where((issue) =>
              issue.id.isNotEmpty &&
              !sent.contains(issue.id) &&
              failedIds.contains(issue.id))
          .length;
      pushed += sent.length - rejected;
      failed += rejected + extraConflicts;
    } on DioException {
      return SyncOutcome(
        pushed: pushed,
        failed: payload.values
            .where((section) => section is List)
            .fold<int>(0, (sum, section) => sum + (section as List).length),
        offline: true,
      );
    }

    return SyncOutcome(pushed: pushed, failed: failed);
  }

  Future<void> _markCategoriesSynced(
      List<db.Category> rows, Set<String> failedIds) async {
    for (final c in rows) {
      if (failedIds.contains(c.id)) continue;
      await (_db.update(_db.categories)..where((r) => r.id.equals(c.id)))
          .write(const db.CategoriesCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markSubcategoriesSynced(
      List<db.Subcategory> rows, Set<String> failedIds) async {
    for (final s in rows) {
      if (failedIds.contains(s.id)) continue;
      await (_db.update(_db.subcategories)..where((r) => r.id.equals(s.id)))
          .write(const db.SubcategoriesCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markCreditCardsSynced(
      List<db.CreditCard> rows, Set<String> failedIds) async {
    for (final c in rows) {
      if (failedIds.contains(c.id)) continue;
      await (_db.update(_db.creditCards)..where((r) => r.id.equals(c.id)))
          .write(const db.CreditCardsCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markTransactionsSynced(
      List<db.Transaction> rows, Set<String> failedIds) async {
    for (final t in rows) {
      if (failedIds.contains(t.id)) continue;
      await (_db.update(_db.transactions)..where((r) => r.id.equals(t.id)))
          .write(const db.TransactionsCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markRecurringSynced(
      List<db.RecurringTransaction> rows, Set<String> failedIds) async {
    for (final r in rows) {
      if (failedIds.contains(r.id)) continue;
      await (_db.update(_db.recurringTransactions)
            ..where((x) => x.id.equals(r.id)))
          .write(
              const db.RecurringTransactionsCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markPlansSynced(
      List<db.BudgetPlan> rows, Set<String> failedIds) async {
    for (final p in rows) {
      if (failedIds.contains(p.id)) continue;
      await (_db.update(_db.budgetPlans)..where((x) => x.id.equals(p.id)))
          .write(const db.BudgetPlansCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markReceiptsSynced(
      List<db.Receipt> rows, Set<String> failedIds) async {
    for (final r in rows) {
      if (failedIds.contains(r.id)) continue;
      await (_db.update(_db.receipts)..where((x) => x.id.equals(r.id)))
          .write(const db.ReceiptsCompanion(isSynced: Value(true)));
      await (_db.update(_db.receiptItems)
            ..where((x) => x.receiptId.equals(r.id)))
          .write(const db.ReceiptItemsCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markGoalsSynced(
      List<db.Goal> rows, Set<String> failedIds) async {
    for (final g in rows) {
      if (failedIds.contains(g.id)) continue;
      await (_db.update(_db.goals)..where((x) => x.id.equals(g.id)))
          .write(const db.GoalsCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markTagsSynced(List<db.Tag> rows, Set<String> failedIds) async {
    for (final t in rows) {
      if (failedIds.contains(t.id)) continue;
      await (_db.update(_db.tags)..where((x) => x.id.equals(t.id)))
          .write(const db.TagsCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markAppSettingsSynced(
      List<db.AppSetting> rows, Set<String> failedIds) async {
    for (final s in rows) {
      if (failedIds.contains(s.key)) continue;
      await (_db.update(_db.appSettings)..where((x) => x.key.equals(s.key)))
          .write(const db.AppSettingsCompanion(isSynced: Value(true)));
    }
  }

  Future<void> _markBudgetAlertsSynced(
      List<db.BudgetAlert> rows, Set<String> failedIds) async {
    for (final a in rows) {
      if (failedIds.contains(a.id)) continue;
      await (_db.update(_db.budgetAlerts)..where((x) => x.id.equals(a.id)))
          .write(const db.BudgetAlertsCompanion(isSynced: Value(true)));
    }
  }

  /// Aplica no servidor as eliminacoes feitas offline.
  ///
  /// Uma lápide so e removida quando o servidor confirma a eliminacao; caso
  /// contrario fica para a proxima tentativa.
  Future<int> _pushDeletions() async {
    final tombstones = await _db.select(_db.pendingDeletions).get();
    if (tombstones.isEmpty) return 0;

    final payload = [
      for (final tomb in tombstones)
        {'type': tomb.entityType, 'id': tomb.remoteId}
    ];

    try {
      final response = await _dioClient.dio.post(
        ApiEndpoints.syncDeletions,
        data: {'deletions': payload},
      );
      if (response.statusCode != 200) return 0;

      final data = response.data is Map ? response.data['data'] : null;
      final failed = <String>{};
      if (data is Map && data['failed'] is List) {
        for (final item in data['failed'] as List) {
          if (item is Map) failed.add('${item['type']}:${item['id']}');
        }
      }

      var applied = 0;
      for (final tomb in tombstones) {
        if (failed.contains('${tomb.entityType}:${tomb.remoteId}')) continue;
        await (_db.delete(_db.pendingDeletions)
              ..where((d) => d.id.equals(tomb.id)))
            .go();
        applied++;
      }
      return applied;
    } on DioException {
      // Offline: as lápides continuam guardadas.
      return 0;
    }
  }

  /// Regista uma eliminacao para ser enviada na proxima sincronizacao.
  ///
  /// Sem isto, uma restauracao traria de volta o que o utilizador apagou.
  Future<void> tombstone(String entityType, String remoteId) async {
    if (await isGuestMode()) return;
    await _db.into(_db.pendingDeletions).insertOnConflictUpdate(
          db.PendingDeletionsCompanion.insert(
            id: _uuid.v4(),
            entityType: entityType,
            remoteId: remoteId,
            createdAt: DateTime.now(),
          ),
        );
  }

  /// Remove uma lápide pendente quando o registo volta a ser gravado localmente.
  Future<void> clearTombstone(String entityType, String remoteId) async {
    await (_db.delete(_db.pendingDeletions)
          ..where((d) =>
              d.entityType.equals(entityType) & d.remoteId.equals(remoteId)))
        .go();
  }

  // -------------------------------------------------------------------- pull

  /// Baixa apenas as alteracoes novas do servidor desde o ultimo cursor
  /// (`serverTime`) salvo para o utilizador atual.
  ///
  /// Na primeira execucao sem cursor salvo, faz um pull completo com merge
  /// seguro (respeitando registos locais `isSynced == false` e tombstones) e
  /// grava o `serverTime` para os proximos deltas serem instantaneos.
  Future<SyncOutcome> pullDelta() {
    final running = _runningPull;
    if (running != null) {
      // Ja existe um pull em curso: pede para repetir assim que terminar.
      _pendingPull = true;
      return running;
    }

    final future = _pullDeltaOnce();
    _runningPull = future;
    return future.whenComplete(() => _runningPull = null);
  }

  Future<SyncOutcome> _pullDeltaOnce() async {
    _pendingPull = false;

    if (await isGuestMode()) {
      return const SyncOutcome(
        skipped: true,
        message: 'Modo convidado: os dados ficam apenas no aparelho.',
      );
    }

    final userId = await currentUserId();

    var totalPulled = 0;
    SyncOutcome? last;
    // Seguranca: no maximo 3 pulls consecutivos, mesmo que cheguem mais
    // eventos durante a repeticao.
    for (var attempt = 0; attempt < 3; attempt++) {
      _pendingPull = false;
      final since = await _readCursor(userId);
      last = await _pullFromServer(userId: userId, since: since);
      totalPulled += last.pulled;
      if (!_pendingPull) break;
    }
    _pendingPull = false;

    final base = last ?? const SyncOutcome();
    return SyncOutcome(
      pushed: base.pushed,
      pulled: totalPulled,
      failed: base.failed,
      skipped: base.skipped,
      offline: base.offline,
      message: base.message,
    );
  }

  /// Baixa os dados do utilizador a partir do servidor.
  ///
  /// [onlyIfEmpty] evita sobrepor dados locais quando o aparelho ja tem
  /// informacao (ex.: sincronizacao automatica ao abrir a app).
  Future<SyncOutcome> restore({bool onlyIfEmpty = false}) async {
    if (await isGuestMode()) {
      return const SyncOutcome(
        skipped: true,
        message: 'Modo convidado: os dados ficam apenas no aparelho.',
      );
    }

    if (onlyIfEmpty) {
      final hasLocal = await localTransactionCount();
      if (hasLocal > 0) {
        return const SyncOutcome(
            skipped: true, message: 'Dados locais activos.');
      }
    }

    final userId = await currentUserId();
    return _pullFromServer(userId: userId);
  }

  Future<SyncOutcome> _pullFromServer({
    required String userId,
    String? since,
  }) async {
    Map<String, dynamic> data;
    try {
      final response = await _dioClient.dio.get(
        ApiEndpoints.sync,
        queryParameters:
            (since != null && since.isNotEmpty) ? {'since': since} : null,
      );
      final body = response.data;
      final raw = body is Map ? body['data'] : null;
      if (raw is! Map) {
        return const SyncOutcome(message: 'Resposta invalida do servidor.');
      }
      data = Map<String, dynamic>.from(raw);
    } on DioException {
      return const SyncOutcome(offline: true);
    }

    final tombstones = await _db.select(_db.pendingDeletions).get();
    final blocked = <String>{
      for (final t in tombstones) '${t.entityType}:${t.remoteId}'
    };

    var hadSkippedItems = false;
    var pulled = 0;
    pulled += await _restoreCategories(data['categories'], userId, blocked);
    pulled +=
        await _restoreSubcategories(data['subcategories'], userId, blocked);
    pulled += await _restoreCreditCards(data['creditCards'], userId, blocked);
    pulled += await _restoreTags(data['tags'], userId, blocked);
    pulled += await _restoreTransactions(data['transactions'], userId, blocked);
    pulled += await _restoreReceipts(data['receipts'], blocked);
    pulled +=
        await _restoreRecurring(data['recurringTransactions'], userId, blocked);
    pulled += await _restorePlans(data['budgetPlans'], userId, blocked);
    pulled += await _restoreGoals(data['goals'], blocked);
    pulled += await _restoreAppSettings(data['appSettings'], blocked);
    pulled += await _restoreBudgetAlerts(data['budgetAlerts'], blocked);
    pulled += await _applyRemoteDeletions(data['deletions']);

    hadSkippedItems = hadSkippedItems ||
        await _hasPendingLocalConflict(data, blocked) ||
        _hasBlockedRemoteItem(data, blocked);
    if (!hadSkippedItems) {
      await _saveCursor(userId, data['serverTime']?.toString());
    }

    // Num aparelho novo ou apos novos lancamentos os lembretes sao reagendados.
    if (pulled > 0) await _rescheduleRestoredReminders();

    return SyncOutcome(
      pulled: pulled,
      skipped: hadSkippedItems,
      message: hadSkippedItems
          ? 'Itens pulados: versao local pendente. Tente sincronizar novamente.'
          : null,
    );
  }

  Future<bool> _hasPendingLocalConflict(
    Map<String, dynamic> data,
    Set<String> blocked,
  ) async {
    final raw = data['transactions'];
    if (raw is! List) return false;
    final ids = <String>{
      for (final item in raw)
        if (item is Map && item['id']?.toString().isNotEmpty == true)
          item['id']!.toString(),
    };
    if (ids.isEmpty) return false;
      final rows = await (_db.select(_db.transactions)
            ..where((t) => t.isSynced.equals(false) & t.id.isIn(ids)))
          .get();
    return rows.any((row) => !blocked.contains('transaction:${row.id}'));
  }

  bool _hasBlockedRemoteItem(
    Map<String, dynamic> data,
    Set<String> blocked,
  ) {
    const sections = <String, String>{
      'categories': 'category',
      'subcategories': 'subcategory',
      'creditCards': 'creditCard',
      'tags': 'tag',
      'transactions': 'transaction',
      'receipts': 'receipt',
      'recurringTransactions': 'recurring',
      'budgetPlans': 'budgetPlan',
      'goals': 'goal',
      'appSettings': 'appSetting',
      'budgetAlerts': 'budgetAlert',
    };
    for (final entry in sections.entries) {
      final raw = data[entry.key];
      if (raw is! List) continue;
      for (final item in raw) {
        if (item is! Map) continue;
        final id = item['id']?.toString() ?? item['key']?.toString();
        if (id != null && id.isNotEmpty && blocked.contains('${entry.value}:$id')) {
          return true;
        }
      }
    }
    return false;
  }

  Future<int> _restoreCategories(
      dynamic raw, String userId, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.categories).get()) row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      if (id == null || id.isEmpty) continue;
      if (blocked.contains('category:$id')) continue;

      final name = json['name']?.toString() ?? '';
      if (name.isEmpty) continue;

      final color =
          (json['color'] is num) ? (json['color'] as num).toInt() : 0;
      final icon = json['icon']?.toString() ?? 'category';
      final isDefault = json['isDefault'] as bool? ?? false;
      final isExpenseDefault = json['isExpenseDefault'] as bool? ?? true;
      final sortOrder =
          (json['sortOrder'] is num) ? (json['sortOrder'] as num).toInt() : 0;

      final existing = local[id];
      // Categorias locais pendentes de envio sao mais recentes.
      if (existing != null) {
        if (!existing.isSynced) continue;
        if (existing.name == name &&
            existing.color == color &&
            existing.icon == icon &&
            existing.isDefault == isDefault &&
            existing.isExpenseDefault == isExpenseDefault &&
            existing.sortOrder == sortOrder) {
          continue;
        }
      }

      await _db.into(_db.categories).insertOnConflictUpdate(
            db.CategoriesCompanion(
              id: Value(id),
              name: Value(name),
              color: Value(color),
              icon: Value(icon),
              isDefault: Value(isDefault),
              isExpenseDefault: Value(isExpenseDefault),
              sortOrder: Value(sortOrder),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreSubcategories(
      dynamic raw, String userId, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.subcategories).get()) row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      final categoryId = json['categoryId']?.toString();
      if (id == null || id.isEmpty || categoryId == null) continue;
      if (blocked.contains('subcategory:$id')) continue;

      final subName = json['name']?.toString() ?? '';
      final subSortOrder =
          (json['sortOrder'] is num) ? (json['sortOrder'] as num).toInt() : 0;

      final existing = local[id];
      if (existing != null) {
        if (!existing.isSynced) continue;
        if (existing.categoryId == categoryId &&
            existing.name == subName &&
            existing.sortOrder == subSortOrder) {
          continue;
        }
      }

      await _db.into(_db.subcategories).insertOnConflictUpdate(
            db.SubcategoriesCompanion(
              id: Value(id),
              categoryId: Value(categoryId),
              name: Value(subName),
              sortOrder: Value(subSortOrder),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreCreditCards(
      dynamic raw, String userId, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.creditCards).get()) row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      if (id == null || id.isEmpty) continue;
      if (blocked.contains('credit_card:$id') ||
          blocked.contains('creditCard:$id')) continue;

      final cardName = json['name']?.toString() ?? '';
      final cardColor =
          (json['color'] is num) ? (json['color'] as num).toInt() : 0;
      final lastFour = json['lastFourDigits']?.toString() ?? '';
      final brand = json['brand']?.toString() ?? '';
      final limitAmount = _toDouble(json['limitAmount']);
      final closingDay =
          (json['closingDay'] is num) ? (json['closingDay'] as num).toInt() : 1;
      final dueDay =
          (json['dueDay'] is num) ? (json['dueDay'] as num).toInt() : 1;
      final isActive = json['isActive'] as bool? ?? true;
      final sortOrder =
          (json['sortOrder'] is num) ? (json['sortOrder'] as num).toInt() : 0;

      final existing = local[id];
      if (existing != null) {
        if (!existing.isSynced) continue;
        if (existing.name == cardName &&
            existing.color == cardColor &&
            existing.lastFourDigits == lastFour &&
            existing.brand == brand &&
            existing.limitAmount == limitAmount &&
            existing.closingDay == closingDay &&
            existing.dueDay == dueDay &&
            existing.isActive == isActive &&
            existing.sortOrder == sortOrder) {
          continue;
        }
      }

      await _db.into(_db.creditCards).insertOnConflictUpdate(
            db.CreditCardsCompanion(
              id: Value(id),
              name: Value(cardName),
              color: Value(cardColor),
              lastFourDigits: Value(lastFour),
              brand: Value(brand),
              limitAmount: Value(limitAmount),
              closingDay: Value(closingDay),
              dueDay: Value(dueDay),
              isActive: Value(isActive),
              sortOrder: Value(sortOrder),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreTags(
      dynamic raw, String userId, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.tags).get()) row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      final name = json['name']?.toString() ?? '';
      if (id == null || id.isEmpty || name.isEmpty) continue;
      if (blocked.contains('tag:$id')) continue;

      final createdAt = _optionalDate(json['createdAt']) ?? DateTime.now();
      final updatedAt = _optionalDate(json['updatedAt']) ?? createdAt;

      final existing = local[id];
      if (existing != null) {
        if (!existing.isSynced) continue;
        if (!updatedAt.isAfter(existing.updatedAt)) continue;
      }

      await _db.into(_db.tags).insertOnConflictUpdate(
            db.TagsCompanion(
              id: Value(id),
              userId: Value(json['userId']?.toString() ?? userId),
              name: Value(name),
              color: Value((json['color'] is num)
                  ? (json['color'] as num).toInt()
                  : 0xFF2D9CDB),
              icon: Value(json['icon']?.toString() ?? 'sell'),
              kind: Value(json['kind']?.toString() ?? 'tag'),
              startDate: Value(_optionalDate(json['startDate'])),
              endDate: Value(_optionalDate(json['endDate'])),
              isArchived: Value(json['isArchived'] as bool? ?? false),
              createdAt: Value(createdAt),
              updatedAt: Value(updatedAt),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreTransactions(
      dynamic raw, String userId, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.transactions).get()) row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      if (id == null || id.isEmpty) continue;
      if (blocked.contains('transaction:$id')) continue;

      final date = _requiredDateLocal(json['date']);
      if (date == null) continue;

      final createdAt = _requiredDateLocal(json['createdAt']) ?? date;
      final updatedAt = _requiredDateLocal(json['updatedAt']) ?? createdAt;

      final existing = local[id];
      if (existing != null) {
        // Alteracoes locais ainda nao enviadas ganham.
        if (!existing.isSynced) continue;
        if (!updatedAt.isAfter(existing.updatedAt)) continue;
      }

      final incomingReceiptId = json['receiptId']?.toString();
      final resolvedReceiptId =
          (incomingReceiptId != null && incomingReceiptId.isNotEmpty)
              ? incomingReceiptId
              : existing?.receiptId;

      await _db.into(_db.transactions).insertOnConflictUpdate(
            db.TransactionsCompanion(
              id: Value(id),
              userId: Value(json['userId']?.toString() ?? userId),
              amount: Value(_toDouble(json['amount'])),
              description: Value(json['description']?.toString() ?? ''),
              date: Value(date),
              categoryId: Value(json['categoryId']?.toString()),
              subcategoryId: Value(json['subcategoryId']?.toString()),
              creditCardId: Value(json['creditCardId']?.toString()),
              paymentMethod: Value(json['paymentMethod']?.toString() ?? ''),
              isExpense: Value(json['isExpense'] as bool? ?? true),
              isInstallment: Value(json['isInstallment'] as bool? ?? false),
              installmentNumber: Value(json['installmentNumber'] as int? ?? 1),
              totalInstallments: Value(json['totalInstallments'] as int? ?? 1),
              installmentGroupId: Value(json['installmentGroupId']?.toString()),
              isPaid: Value(json['isPaid'] as bool? ?? true),
              notes: Value(json['notes']?.toString()),
              ownerId: Value(json['ownerId']?.toString()),
              partnerSynced: Value(json['partnerSynced'] as bool? ?? false),
              reminderEnabled: Value(json['reminderEnabled'] as bool? ?? false),
              receiptId: Value(resolvedReceiptId),
              tagId: Value(json['tagId']?.toString()),
              createdAt: Value(createdAt),
              updatedAt: Value(updatedAt),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreReceipts(dynamic raw, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.receipts).get()) row.id: row
    };
    var count = 0;
    for (final entry in raw) {
      if (entry is! Map) continue;
      final json = Map<String, dynamic>.from(entry);
      final id = json['id']?.toString();
      if (id == null || id.isEmpty) continue;
      if (blocked.contains('receipt:$id')) continue;

      final existing = local[id];
      if (existing != null && !existing.isSynced) continue;

      final issueDate = _requiredDateLocal(json['issueDate']) ?? DateTime.now();
      final createdAt = _requiredDateLocal(json['createdAt']) ?? issueDate;
      final updatedAt = _optionalDate(json['updatedAt']) ?? createdAt;
      final transactionId = json['transactionId']?.toString() ?? '';
      final totalAmount = _toDouble(json['totalAmount']);
      final discountAmount = _toDouble(json['discountAmount']);
      final rawItems = json['items'];

      var itemsGrossSum = 0.0;
      if (rawItems is List) {
        for (final itemRaw in rawItems) {
          if (itemRaw is! Map) continue;
          final gross = _toDouble(itemRaw['grossTotal']);
          if (gross > 0) {
            itemsGrossSum += gross;
          } else {
            itemsGrossSum += _toDouble(itemRaw['totalPrice']) +
                _toDouble(itemRaw['discount']);
          }
        }
      }
      final rawSubtotal = _toDouble(json['subtotalAmount']);
      final subtotalAmount = rawSubtotal > 0
          ? rawSubtotal
          : (itemsGrossSum > 0 ? itemsGrossSum : totalAmount + discountAmount);
      final rawTotalDiscount = _toDouble(json['totalDiscount']);
      final totalDiscount = rawTotalDiscount > 0
          ? rawTotalDiscount
          : (subtotalAmount > totalAmount
              ? subtotalAmount - totalAmount
              : discountAmount);

      await _db.transaction(() async {
        await _db.into(_db.receipts).insertOnConflictUpdate(
              db.ReceiptsCompanion(
                id: Value(id),
                transactionId: Value(transactionId),
                establishmentName:
                    Value(json['establishmentName']?.toString() ?? ''),
                establishmentCnpj:
                    Value(json['establishmentCnpj']?.toString() ?? ''),
                issueDate: Value(issueDate),
                totalAmount: Value(totalAmount),
                subtotalAmount: Value(subtotalAmount),
                totalDiscount: Value(totalDiscount < 0 ? 0.0 : totalDiscount),
                discountAmount: Value(discountAmount),
                paymentMethod: Value(json['paymentMethod']?.toString() ?? ''),
                accessKey: Value(json['accessKey']?.toString()),
                rawUrl: Value(json['rawUrl']?.toString()),
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
                isSynced: const Value(true),
              ),
            );

        await (_db.delete(_db.receiptItems)
              ..where((i) => i.receiptId.equals(id)))
            .go();

        if (rawItems is List) {
          for (var idx = 0; idx < rawItems.length; idx++) {
            final itemRaw = rawItems[idx];
            if (itemRaw is! Map) continue;
            final item = Map<String, dynamic>.from(itemRaw);
            final itemId = item['id']?.toString();
            final itemNet = _toDouble(item['totalPrice']);
            final itemDiscount = _toDouble(item['discount']);
            final rawItemGross = _toDouble(item['grossTotal']);
            final itemGross =
                rawItemGross > 0 ? rawItemGross : itemNet + itemDiscount;
            await _db.into(_db.receiptItems).insert(
                  db.ReceiptItemsCompanion(
                    id: Value(
                      (itemId != null && itemId.isNotEmpty)
                          ? itemId
                          : _uuid.v4(),
                    ),
                    receiptId: Value(id),
                    name: Value(item['name']?.toString() ?? ''),
                    code: Value(item['code']?.toString()),
                    quantity: Value(
                      item['quantity'] == null
                          ? 1.0
                          : _toDouble(item['quantity']),
                    ),
                    unit: Value(item['unit']?.toString() ?? 'UN'),
                    unitPrice: Value(_toDouble(item['unitPrice'])),
                    grossTotal: Value(itemGross),
                    totalPrice: Value(itemNet),
                    discount: Value(itemDiscount),
                    category: Value(item['category']?.toString() ?? 'Outros'),
                    sortOrder: Value(
                      (item['sortOrder'] is num)
                          ? (item['sortOrder'] as num).toInt()
                          : idx,
                    ),
                    createdAt:
                        Value(_optionalDate(item['createdAt']) ?? createdAt),
                    updatedAt:
                        Value(_optionalDate(item['updatedAt']) ?? updatedAt),
                    isSynced: const Value(true),
                  ),
                );
          }
        }

        if (transactionId.isNotEmpty) {
          await (_db.update(_db.transactions)
                ..where(
                  (t) =>
                      t.id.equals(transactionId) &
                      (t.receiptId.isNull() | t.receiptId.equals('')),
                ))
              .write(db.TransactionsCompanion(receiptId: Value(id)));
        }
      });
      count++;
    }
    return count;
  }

  Future<int> _restoreRecurring(
      dynamic raw, String userId, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.recurringTransactions).get())
        row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      if (id == null || id.isEmpty) continue;
      if (blocked.contains('recurring:$id')) continue;

      final startDate = _requiredDateLocal(json['startDate']);
      final nextDueDate = _requiredDateLocal(json['nextDueDate']);
      if (startDate == null || nextDueDate == null) continue;

      final existing = local[id];
      if (existing != null && !existing.isSynced) continue;

      await _db.into(_db.recurringTransactions).insertOnConflictUpdate(
            db.RecurringTransactionsCompanion(
              id: Value(id),
              userId: Value(json['userId']?.toString() ?? userId),
              description: Value(json['description']?.toString() ?? ''),
              amount: Value(_toDouble(json['amount'])),
              type: Value(json['type']?.toString() ?? 'expense'),
              categoryId: Value(json['categoryId']?.toString()),
              subcategoryId: Value(json['subcategoryId']?.toString()),
              creditCardId: Value(json['creditCardId']?.toString()),
              frequency: Value(json['frequency']?.toString() ?? 'monthly'),
              dayOfMonth: Value(json['dayOfMonth'] as int? ?? 1),
              startDate: Value(startDate),
              endDate: Value(_optionalDate(json['endDate'])),
              isActive: Value(json['isActive'] as bool? ?? true),
              nextDueDate: Value(nextDueDate),
              lastGeneratedAt: Value(_optionalDate(json['lastGeneratedAt'])),
              createdAt: Value(_requiredDateLocal(json['createdAt']) ?? startDate),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  /// Planos individuais voltam para o aparelho; os do casal vem do parceiro.
  Future<int> _restorePlans(dynamic raw, String userId, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.budgetPlans).get())
        '${row.month.year}-${row.month.month.toString().padLeft(2, '0')}:${row.scope}':
            row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final planId = json['id']?.toString();
      if (planId != null &&
          planId.isNotEmpty &&
          (blocked.contains('budget_plan:$planId') ||
              blocked.contains('budgetPlan:$planId'))) {
        continue;
      }
      final month = _requiredDateLocal(json['month']);
      if (month == null) continue;

      final scope =
          json['scope']?.toString() == 'couple' ? 'couple' : 'individual';
      if (blocked.contains(
          'budget_plan:${month.year}-${month.month.toString().padLeft(2, '0')}:$scope')) {
        continue;
      }
      final updatedAt =
          _requiredDateLocal(json['updatedAt']) ?? DateTime.now();
      final key =
          '${month.year}-${month.month.toString().padLeft(2, '0')}:$scope';
      final existing = local[key];

      if (existing != null) {
        if (!existing.isSynced) continue;
        if (!updatedAt.isAfter(existing.updatedAt)) continue;
      }

      final normalized = DateTime(month.year, month.month, 1);
      final id = (existing?.id ?? json['id']?.toString() ?? '').trim();
      await _db.into(_db.budgetPlans).insertOnConflictUpdate(
            db.BudgetPlansCompanion(
              id: Value(id.isEmpty ? _uuid.v4() : id),
              userId: Value(userId),
              month: Value(normalized),
              scope: Value(scope),
              incomeMode: Value(json['incomeMode']?.toString() ?? 'manual'),
              manualIncome: Value(_toDouble(json['manualIncome'])),
              monthlyBudget: Value(_toDouble(json['monthlyBudget'])),
              categoriesJson:
                  Value(_jsonString(json['categories'], fallback: '[]')),
              notificationsJson:
                  Value(_jsonString(json['notifications'], fallback: '{}')),
              createdAt: Value(_requiredDateLocal(json['createdAt']) ?? normalized),
              updatedAt: Value(updatedAt),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreGoals(dynamic raw, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.goals).get()) row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      final name = json['name']?.toString() ?? '';
      if (id == null || id.isEmpty || name.isEmpty) continue;
      if (blocked.contains('goal:$id')) continue;

      final createdAt = _optionalDate(json['createdAt']) ?? DateTime.now();
      final updatedAt = _optionalDate(json['updatedAt']) ?? createdAt;

      final existing = local[id];
      if (existing != null) {
        if (!existing.isSynced) continue;
        final existingUpdated = existing.updatedAt ?? existing.createdAt;
        if (!updatedAt.isAfter(existingUpdated)) continue;
      }

      await _db.into(_db.goals).insertOnConflictUpdate(
            db.GoalsCompanion(
              id: Value(id),
              name: Value(name),
              targetAmount: Value(_toDouble(json['targetAmount'])),
              savedAmount: Value(_toDouble(json['savedAmount'])),
              targetDate: Value(_optionalDate(json['targetDate'])),
              color: Value((json['color'] is num)
                  ? (json['color'] as num).toInt()
                  : 0xFF2EC4B6),
              isArchived: Value(json['isArchived'] as bool? ?? false),
              createdAt: Value(createdAt),
              updatedAt: Value(updatedAt),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreAppSettings(dynamic raw, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.appSettings).get()) row.key: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final key = json['key']?.toString();
      if (key == null || key.isEmpty) continue;
      if (blocked.contains('app_setting:$key') ||
          blocked.contains('appSetting:$key')) {
        continue;
      }

      final settingValue = json['value']?.toString() ?? '';
      final existing = local[key];
      if (existing != null) {
        if (!existing.isSynced) continue;
        if (existing.value == settingValue) continue;
      }

      await _db.into(_db.appSettings).insertOnConflictUpdate(
            db.AppSettingsCompanion(
              key: Value(key),
              value: Value(settingValue),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  Future<int> _restoreBudgetAlerts(dynamic raw, Set<String> blocked) async {
    if (raw is! List) return 0;
    final local = {
      for (final row in await _db.select(_db.budgetAlerts).get()) row.id: row
    };
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final json = Map<String, dynamic>.from(item);
      final id = json['id']?.toString();
      if (id == null || id.isEmpty) continue;
      if (blocked.contains('budget_alert:$id') ||
          blocked.contains('budgetAlert:$id')) {
        continue;
      }

      final triggeredAt = _optionalDate(json['triggeredAt']);
      if (triggeredAt == null) continue;

      final existing = local[id];
      if (existing != null && !existing.isSynced) continue;

      await _db.into(_db.budgetAlerts).insertOnConflictUpdate(
            db.BudgetAlertsCompanion(
              id: Value(id),
              planId: Value(json['planId']?.toString() ?? ''),
              categoryId: Value(json['categoryId']?.toString() ?? ''),
              categoryName: Value(json['categoryName']?.toString() ?? ''),
              scope: Value(json['scope']?.toString() == 'couple'
                  ? 'couple'
                  : 'individual'),
              threshold: Value((json['threshold'] is num)
                  ? (json['threshold'] as num).toInt()
                  : 80),
              spentAmount: Value(_toDouble(json['spentAmount'])),
              allocatedAmount: Value(_toDouble(json['allocatedAmount'])),
              triggeredAt: Value(triggeredAt),
              read: Value(json['read'] as bool? ?? false),
              dismissed: Value(json['dismissed'] as bool? ?? false),
              isSynced: const Value(true),
            ),
          );
      count++;
    }
    return count;
  }

  /// Aplica localmente as exclusoes propagadas pelo servidor no delta sync.
  ///
  /// Remove apenas registos ja sincronizados (`isSynced == true`) para nunca
  /// descartar alteracoes locais ainda pendentes de envio.
  Future<int> _applyRemoteDeletions(dynamic raw) async {
    if (raw is! List || raw.isEmpty) return 0;
    var count = 0;
    for (final item in raw) {
      if (item is! Map) continue;
      final type = item['type']?.toString();
      final id = item['id']?.toString();
      if (type == null || id == null || id.isEmpty) continue;

      var deleted = 0;
      switch (type) {
        case 'transaction':
          deleted = await (_db.delete(_db.transactions)
                ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
              .go();
        case 'recurring':
          deleted = await (_db.delete(_db.recurringTransactions)
                ..where((r) => r.id.equals(id) & r.isSynced.equals(true)))
              .go();
        case 'category':
          deleted = await (_db.delete(_db.categories)
                ..where((c) => c.id.equals(id) & c.isSynced.equals(true)))
              .go();
        case 'subcategory':
          deleted = await (_db.delete(_db.subcategories)
                ..where((s) => s.id.equals(id) & s.isSynced.equals(true)))
              .go();
        case 'tag':
          deleted = await (_db.delete(_db.tags)
                ..where((t) => t.id.equals(id) & t.isSynced.equals(true)))
              .go();
        case 'credit_card':
        case 'creditCard':
          deleted = await (_db.delete(_db.creditCards)
                ..where((c) => c.id.equals(id) & c.isSynced.equals(true)))
              .go();
        case 'receipt':
          deleted = await (_db.delete(_db.receipts)
                ..where((r) => r.id.equals(id) & r.isSynced.equals(true)))
              .go();
          if (deleted > 0) {
            await (_db.delete(_db.receiptItems)
                  ..where((i) => i.receiptId.equals(id)))
                .go();
            await (_db.update(_db.transactions)
                  ..where((t) => t.receiptId.equals(id)))
                .write(const db.TransactionsCompanion(receiptId: Value(null)));
          }
        case 'goal':
          deleted = await (_db.delete(_db.goals)
                ..where((g) => g.id.equals(id) & g.isSynced.equals(true)))
              .go();
        case 'app_setting':
        case 'appSetting':
          deleted = await (_db.delete(_db.appSettings)
                ..where((s) => s.key.equals(id) & s.isSynced.equals(true)))
              .go();
        case 'budget_alert':
        case 'budgetAlert':
          deleted = await (_db.delete(_db.budgetAlerts)
                ..where((a) => a.id.equals(id) & a.isSynced.equals(true)))
              .go();
        case 'budget_plan':
        case 'budgetPlan':
          deleted = await (_db.delete(_db.budgetPlans)
                ..where((p) => p.id.equals(id) & p.isSynced.equals(true)))
              .go();
        default:
          continue;
      }
      if (deleted > 0) count++;
    }
    return count;
  }

  /// Reagenda no sistema operativo os lembretes restaurados do servidor.
  Future<void> _rescheduleRestoredReminders() async {
    try {
      await TransactionReminderService.instance.syncAllFromDatabase(_db);
    } catch (_) {
      // Um lembrete que falha nao impede o restauro dos dados.
    }
  }

  // --------------------------------------------------------------- helpers

  static String _utcIso(DateTime date) => date.toUtc().toIso8601String();

  static String? _utcIsoOrNull(DateTime? date) =>
      date?.toUtc().toIso8601String();

  Map<String, dynamic> _transactionToJson(db.Transaction t) => {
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
        'baseUpdatedAt': _utcIso(t.updatedAt),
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

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _optionalDate(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    return parsed?.toLocal();
  }

  static DateTime? _requiredDateLocal(dynamic value) {
    if (value == null) return null;
    final parsed = DateTime.tryParse(value.toString());
    return parsed?.toLocal();
  }

  static dynamic _decodeJson(String raw, {required dynamic fallback}) {
    if (raw.trim().isEmpty) return fallback;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return fallback;
    }
  }

  static String _jsonString(dynamic value, {required String fallback}) {
    if (value == null) return fallback;
    if (value is String) return value.trim().isEmpty ? fallback : value;
    return jsonEncode(value);
  }
}
