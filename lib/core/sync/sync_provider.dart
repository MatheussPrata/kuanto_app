import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:kuanto_app/core/sync/sync_events_client.dart';
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/goals/provider/goals_provider.dart';
import 'package:kuanto_app/features/home_widgets/services/home_widget_service.dart';
import 'package:kuanto_app/features/insights/provider/insights_provider.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/insights/provider/monthly_wrapped_provider.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/sharing/provider/sharing_provider.dart';
import 'package:kuanto_app/features/tags/provider/tags_provider.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/vaults/provider/vaults_provider.dart';

/// Reuses the process-wide [SyncService] singleton so in-flight push/pull
/// locks are shared by every repository that triggers a sync.
final syncServiceProvider = Provider<SyncService>((ref) => SyncService());

final syncEventsClientProvider = Provider<SyncEventsClient>((ref) {
  final client = SyncEventsClient();
  ref.onDispose(client.dispose);
  return client;
});

/// Estado observável da sincronização na nuvem para feedback discreto na UI.
enum SyncConnectionState { idle, syncing, synced, offline, error }

@immutable
class SyncStatusState {
  const SyncStatusState({
    this.status = SyncConnectionState.idle,
    this.lastSyncedAt,
    this.message,
  });

  final SyncConnectionState status;
  final DateTime? lastSyncedAt;
  final String? message;

  SyncStatusState copyWith({
    SyncConnectionState? status,
    DateTime? lastSyncedAt,
    String? message,
  }) {
    return SyncStatusState(
      status: status ?? this.status,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      message: message,
    );
  }
}

final syncStatusProvider = StateProvider<SyncStatusState>(
  (ref) => const SyncStatusState(),
);

/// Sincronizacao automatica disparada ao abrir a app (offline-first).
///
/// 1. baixa em delta (`?since=`) novidades do servidor (ex.: lancamentos via MCP);
/// 2. envia o que ficou pendente de sessoes anteriores;
/// 3. invalida providers somente se algo realmente chegou (`pulled > 0`);
/// 4. atualiza [syncStatusProvider] para exibir status real (syncing/synced/offline/error).
Future<SyncOutcome> runStartupSync(WidgetRef ref) async {
  ref.read(syncStatusProvider.notifier).state = ref
      .read(syncStatusProvider)
      .copyWith(status: SyncConnectionState.syncing);

  try {
    final service = ref.read(syncServiceProvider);

    final pulled = await service.pullForStartup();
    final pushed = await service.push();

    if (pulled.pulled > 0) {
      invalidateSyncedData(ref);
    }

    final outcome = SyncOutcome(
      pushed: pushed.pushed,
      pulled: pulled.pulled,
      failed: pushed.failed + pulled.failed,
      offline: pulled.offline || pushed.offline,
      message: pulled.message ?? pushed.message,
    );

    if (outcome.failed > 0) {
      ref.read(syncStatusProvider.notifier).state = ref
          .read(syncStatusProvider)
          .copyWith(
            status: SyncConnectionState.error,
            message: outcome.message ?? 'Falha parcial ao sincronizar',
          );
    } else if (outcome.offline) {
      ref.read(syncStatusProvider.notifier).state = ref
          .read(syncStatusProvider)
          .copyWith(
            status: SyncConnectionState.offline,
            message: 'Modo offline — dados salvos localmente',
          );
    } else {
      ref.read(syncStatusProvider.notifier).state = SyncStatusState(
        status: SyncConnectionState.synced,
        lastSyncedAt: DateTime.now(),
      );
    }

    // A trava anti-faxina nunca pode falhar em silencio.
    final reconcileWarning = service.lastReconcileWarning;
    if (reconcileWarning != null) {
      ref.read(syncStatusProvider.notifier).state = ref
          .read(syncStatusProvider)
          .copyWith(
            status: SyncConnectionState.error,
            message: reconcileWarning,
          );
    }

    return outcome;
  } catch (e) {
    ref.read(syncStatusProvider.notifier).state = ref
        .read(syncStatusProvider)
        .copyWith(
          status: SyncConnectionState.error,
          message: 'Erro ao sincronizar: $e',
        );
    rethrow;
  }
}

/// Pull incremental leve disparado por evento SSE em tempo real ou retorno ao
/// foreground (`resumed`). Invalida a UI somente quando `pulled > 0`.
Future<SyncOutcome> runDeltaSync(WidgetRef ref) async {
  try {
    final service = ref.read(syncServiceProvider);
    final pulled = await service.pullDelta();

    if (pulled.pulled > 0) {
      invalidateSyncedData(ref);
    }

    if (pulled.failed > 0) {
      ref.read(syncStatusProvider.notifier).state = ref
          .read(syncStatusProvider)
          .copyWith(
            status: SyncConnectionState.error,
            message: pulled.message ?? 'Falha parcial ao sincronizar',
          );
    } else if (pulled.offline) {
      ref.read(syncStatusProvider.notifier).state = ref
          .read(syncStatusProvider)
          .copyWith(
            status: SyncConnectionState.offline,
            message: 'Modo offline — dados salvos localmente',
          );
    } else if (!pulled.skipped) {
      ref.read(syncStatusProvider.notifier).state = SyncStatusState(
        status: SyncConnectionState.synced,
        lastSyncedAt: DateTime.now(),
      );
    }

    return pulled;
  } catch (_) {
    return const SyncOutcome(offline: true);
  }
}

/// Restauracao explicita, chamada pelo usuario nas configuracoes ou no retry.
Future<SyncOutcome> runFullRestore(WidgetRef ref) async {
  ref.read(syncStatusProvider.notifier).state = ref
      .read(syncStatusProvider)
      .copyWith(status: SyncConnectionState.syncing);

  try {
    final service = ref.read(syncServiceProvider);

    final restored = await service.restore();
    final pushed = await service.push();

    if (restored.hasChanges || pushed.hasChanges) {
      invalidateSyncedData(ref);
    }

    final outcome = SyncOutcome(
      pushed: pushed.pushed,
      pulled: restored.pulled,
      failed: pushed.failed + restored.failed,
      offline: restored.offline || pushed.offline,
      message: restored.message ?? pushed.message,
    );

    if (outcome.failed > 0) {
      ref.read(syncStatusProvider.notifier).state = ref
          .read(syncStatusProvider)
          .copyWith(
            status: SyncConnectionState.error,
            message: outcome.message ?? 'Alguns itens não sincronizaram',
          );
    } else if (outcome.offline) {
      ref.read(syncStatusProvider.notifier).state = ref
          .read(syncStatusProvider)
          .copyWith(
            status: SyncConnectionState.offline,
            message: 'Sem conexão com o servidor',
          );
    } else {
      ref.read(syncStatusProvider.notifier).state = SyncStatusState(
        status: SyncConnectionState.synced,
        lastSyncedAt: DateTime.now(),
      );
    }

    return outcome;
  } catch (e) {
    ref.read(syncStatusProvider.notifier).state = ref
        .read(syncStatusProvider)
        .copyWith(
          status: SyncConnectionState.error,
          message: 'Erro ao sincronizar: $e',
        );
    rethrow;
  }
}

/// Helper centralizado (P0) que consolida a invalidação de todos os providers
/// dependentes após criar, editar ou excluir uma transação.
void invalidateTransactionMutation(WidgetRef ref) {
  ref
    ..invalidate(transactionsListProvider)
    ..invalidate(monthTransactionsProvider)
    ..invalidate(monthlyStatsProvider)
    ..invalidate(recentMonthlyStatsProvider)
    ..invalidate(monthlyCategoryStatsProvider)
    ..invalidate(categoryExpensesProvider)
    ..invalidate(monthPlanningProvider)
    ..invalidate(planningProgressProvider)
    ..invalidate(planningAlertsProvider)
    ..invalidate(unreadAlertsProvider)
    ..invalidate(monthlyIncomeProvider)
    ..invalidate(incomeAttributionProvider)
    ..invalidate(monthSpentTotalProvider)
    ..invalidate(cardsWithSpentProvider)
    ..invalidate(cardCategorySpendingProvider)
    ..invalidate(cardInvoiceAmountProvider)
    ..invalidate(cardInvoicePaidProvider)
    ..invalidate(cardForecastProvider)
    ..invalidate(allCardsTransactionsProvider)
    ..invalidate(dashboardInsightsProvider)
    ..invalidate(monthlyWrappedProvider);
  HomeWidgetService.instance.scheduleSync();
}

void invalidateSyncedData(WidgetRef ref) {
  ref
    ..invalidate(novoDataProvider)
    ..invalidate(categoriesListProvider)
    ..invalidate(recurringListProvider)
    ..invalidate(goalsProvider)
    ..invalidate(sharingConnectionProvider)
    ..invalidate(creditCardsProvider)
    ..invalidate(cardSpentForMonthProvider)
    ..invalidate(cardInvoiceAmountProvider)
    ..invalidate(cardTransactionsProvider)
    ..invalidate(tagsProvider)
    ..invalidate(allTagsProvider)
    ..invalidate(tagSummariesProvider)
    ..invalidate(tagSummariesIncludingArchivedProvider)
    ..invalidate(vaultsListProvider)
    ..invalidate(vaultDetailProvider);
  invalidateTransactionMutation(ref);
}
