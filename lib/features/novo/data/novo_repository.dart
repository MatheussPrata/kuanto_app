import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';

/// Persistência offline-first da camada nova.
///
/// Cada coleção vive numa chave própria de `appSettings` (`novo_*_v1`), que
/// já sincroniza pelo backend atual — o app antigo guarda as chaves sem
/// conhecer o conteúdo e nada quebra nele. Envelope versionado com
/// tombstones e merge por `id + updatedAt` ao salvar.
///
/// Limite conhecido (contrato da Fase 1): o sync atual é por chave inteira;
/// dois aparelhos editando a mesma coleção offline resolvem por último push.
/// Quando a Fase 1 implantar `/api/finance` + listas no sync, esta camada
/// migra para as tabelas próprias usando o payload de `novo_sync_payload.dart`.
class NovoRepository {
  NovoRepository({db.AppDatabase? database, SyncService? syncService})
    : _db = database ?? db.AppDatabase(),
      _sync = syncService ?? SyncService();

  final db.AppDatabase _db;
  final SyncService _sync;

  static const accountsKey = 'novo_accounts_v1';
  static const transfersKey = 'novo_transfers_v1';
  static const debtsKey = 'novo_debts_v1';
  static const investmentsKey = 'novo_investments_v1';
  static const investmentMovementsKey = 'novo_investment_movements_v1';
  static const settlementsKey = 'novo_settlements_v1';
  static const txExtrasKey = 'novo_tx_extras_v1';
  static const coupleKey = 'novo_couple_v1';

  Future<NovoData> load() async {
    final rows = await _db.select(_db.appSettings).get();
    final byKey = {for (final r in rows) r.key: r.value};

    List<T> items<T>(String key, T Function(Map<String, dynamic>) fromJson) {
      final envelope = _decodeEnvelope(byKey[key]);
      return [
        for (final raw in envelope.items)
          if (!envelope.deleted.containsKey('${raw['id'] ?? ''}'))
            fromJson(raw),
      ];
    }

    final extras = items(txExtrasKey, TxExtra.fromJson);
    final coupleRaw = byKey[coupleKey];
    return NovoData(
      accounts: items(accountsKey, NovoAccount.fromJson),
      transfers: items(transfersKey, NovoTransfer.fromJson),
      debts: items(debtsKey, NovoDebt.fromJson),
      investments: items(investmentsKey, NovoInvestment.fromJson),
      investmentMovements: items(
        investmentMovementsKey,
        NovoInvestmentMovement.fromJson,
      ),
      settlements: items(settlementsKey, NovoSettlement.fromJson),
      txExtras: {for (final e in extras) e.transactionId: e},
      couple: coupleRaw == null
          ? const CoupleProfile()
          : CoupleProfile.fromJson(_decodeMap(coupleRaw)),
    );
  }

  Future<void> upsertAccount(NovoAccount a) => _upsert(accountsKey, a.toJson());
  Future<void> addTransfer(NovoTransfer t) => _upsert(transfersKey, t.toJson());
  Future<void> deleteTransfer(String id) => _delete(transfersKey, id);
  Future<void> upsertDebt(NovoDebt d) => _upsert(debtsKey, d.toJson());
  Future<void> upsertInvestment(NovoInvestment i) =>
      _upsert(investmentsKey, i.toJson());
  Future<void> addInvestmentMovement(NovoInvestmentMovement m) =>
      _upsert(investmentMovementsKey, m.toJson());
  Future<void> addSettlement(NovoSettlement s) =>
      _upsert(settlementsKey, s.toJson());
  Future<void> deleteSettlement(String id) => _delete(settlementsKey, id);
  Future<void> setTxExtra(TxExtra e) => _upsert(txExtrasKey, e.toJson());
  Future<void> setCouple(CoupleProfile c) =>
      _write(coupleKey, jsonEncode(c.toJson()));

  Future<void> _upsert(String key, Map<String, dynamic> item) async {
    final current = await _readEnvelope(key);
    final id = '${item['id'] ?? ''}';
    final items = [...current.items];
    final index = items.indexWhere((e) => '${e['id'] ?? ''}' == id);
    if (index >= 0) {
      final existingUpdated = DateTime.tryParse(
        '${items[index]['updatedAt'] ?? ''}',
      );
      final incomingUpdated = DateTime.tryParse('${item['updatedAt'] ?? ''}');
      if (existingUpdated != null &&
          incomingUpdated != null &&
          existingUpdated.isAfter(incomingUpdated)) {
        return; // não sobrescreve registro mais novo
      }
      items[index] = item;
    } else {
      items.add(item);
    }
    final deleted = {...current.deleted}..remove(id);
    await _writeEnvelope(key, items, deleted);
  }

  Future<void> _delete(String key, String id) async {
    final current = await _readEnvelope(key);
    final items = current.items.where((e) => '${e['id'] ?? ''}' != id).toList();
    final deleted = {...current.deleted, id: DateTime.now().toIso8601String()};
    await _writeEnvelope(key, items, deleted);
  }

  Future<({List<Map<String, dynamic>> items, Map<String, String> deleted})>
  _readEnvelope(String key) async {
    final row = await (_db.select(
      _db.appSettings,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return _decodeEnvelope(row?.value);
  }

  ({List<Map<String, dynamic>> items, Map<String, String> deleted})
  _decodeEnvelope(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return (items: const [], deleted: const {});
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return (
          items: [
            for (final e in decoded)
              if (e is Map) Map<String, dynamic>.from(e),
          ],
          deleted: const {},
        );
      }
      if (decoded is Map) {
        final map = Map<String, dynamic>.from(decoded);
        final deletedRaw = map['deleted'];
        return (
          items: [
            for (final e in (map['items'] as List? ?? const []))
              if (e is Map) Map<String, dynamic>.from(e),
          ],
          deleted: {
            if (deletedRaw is Map)
              for (final entry in deletedRaw.entries)
                '${entry.key}': '${entry.value}',
          },
        );
      }
    } catch (_) {
      // JSON corrompido não trava o app: coleção começa vazia.
    }
    return (items: const [], deleted: const {});
  }

  Map<String, dynamic> _decodeMap(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  Future<void> _writeEnvelope(
    String key,
    List<Map<String, dynamic>> items,
    Map<String, String> deleted,
  ) => _write(
    key,
    jsonEncode({
      'version': 1,
      'updatedAt': DateTime.now().toIso8601String(),
      'items': items,
      'deleted': deleted,
    }),
  );

  Future<void> _write(String key, String value) async {
    await _db
        .into(_db.appSettings)
        .insertOnConflictUpdate(
          db.AppSettingsCompanion(
            key: Value(key),
            value: Value(value),
            isSynced: const Value(false),
          ),
        );
    unawaited(_sync.push()); // offline-first: local na hora, push depois
  }
}

final novoRepositoryProvider = Provider<NovoRepository>(
  (ref) => NovoRepository(),
);

class NovoDataNotifier extends StateNotifier<AsyncValue<NovoData>> {
  NovoDataNotifier(this._repository) : super(const AsyncValue.loading()) {
    refresh();
  }

  final NovoRepository _repository;

  Future<void> refresh() async {
    try {
      final data = await _repository.load();
      if (mounted) state = AsyncValue.data(data);
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  Future<void> _after(Future<void> write) async {
    await write;
    await refresh();
  }

  Future<void> upsertAccount(NovoAccount a) =>
      _after(_repository.upsertAccount(a));
  Future<void> addTransfer(NovoTransfer t) =>
      _after(_repository.addTransfer(t));
  Future<void> deleteTransfer(String id) =>
      _after(_repository.deleteTransfer(id));
  Future<void> upsertDebt(NovoDebt d) => _after(_repository.upsertDebt(d));
  Future<void> upsertInvestment(NovoInvestment i) =>
      _after(_repository.upsertInvestment(i));
  Future<void> addInvestmentMovement(NovoInvestmentMovement m) =>
      _after(_repository.addInvestmentMovement(m));
  Future<void> addSettlement(NovoSettlement s) =>
      _after(_repository.addSettlement(s));
  Future<void> deleteSettlement(String id) =>
      _after(_repository.deleteSettlement(id));
  Future<void> setTxExtra(TxExtra e) => _after(_repository.setTxExtra(e));
  Future<void> setCouple(CoupleProfile c) => _after(_repository.setCouple(c));
}

final novoDataProvider =
    StateNotifierProvider<NovoDataNotifier, AsyncValue<NovoData>>(
      (ref) => NovoDataNotifier(ref.watch(novoRepositoryProvider)),
    );
