import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/notifications/notification_permission_service.dart';
import 'package:kuanto_app/core/notifications/notification_permissions_provider.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/core/utils/formatters.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/dashboard/data/dashboard_snapshot.dart';
import 'package:kuanto_app/features/dashboard/provider/privacy_mode_provider.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/balance_sparkline.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/monthly_forecast_card.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/settings_drawer.dart';
import 'package:kuanto_app/features/dashboard/ui/widgets/upcoming_bills.dart';
import 'package:kuanto_app/features/insights/ui/widgets/insights_card.dart';
import 'package:kuanto_app/features/insights/ui/widgets/monthly_wrapped_banner.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/receipts/ui/receipt_navigation.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/transactions/services/transaction_reminder_service.dart';
import 'package:kuanto_app/features/transactions/ui/widgets/card_group_tile.dart';
import 'package:kuanto_app/features/transactions/ui/widgets/card_statement_sheet.dart';
import 'package:kuanto_app/features/transactions/ui/widgets/transaction_tile.dart';
import 'package:kuanto_app/features/transactions/utils/card_transaction_grouper.dart';

const List<String> _monthNames = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];

/// Dashboard principal redesenhado para o Kuanto 3.0 ("Precision Calm Fintech").
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = context.kuanto;
    final c = k.colors;
    final user = ref.watch(currentUserProvider);
    final selectedMonth = ref.watch(selectedMonthProvider);
    final isPrivate = ref.watch(privacyModeProvider);
    final transactionsAsync = ref.watch(monthTransactionsProvider);
    final creditCards =
        ref.watch(creditCardsProvider).valueOrNull ?? const <CreditCardItem>[];
    final cardsById = {for (final card in creditCards) card.id: card};
    final snapshot = ref.watch(dashboardSnapshotProvider).valueOrNull;
    final cachedSnapshot =
        snapshot != null && snapshot.monthKey == monthKeyOf(selectedMonth)
            ? snapshot.transactions
            : null;
    final transactions = transactionsAsync.valueOrNull ?? cachedSnapshot;

    ref.listen<AsyncValue<List<Transaction>>>(monthTransactionsProvider,
        (previous, next) {
      final list = next.valueOrNull;
      if (list != null) {
        unawaited(
          saveDashboardSnapshot(ref.read(selectedMonthProvider), list),
        );
      }
    });

    return Scaffold(
      drawer: const SettingsDrawer(),
      appBar: AppBar(
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: SvgPicture.asset(
              'assets/images/kuanto_logo.svg',
              width: 26,
              height: 26,
            ),
            tooltip: 'Menu',
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        title: Text(
          'Olá, ${user?.username ?? 'Usuário'}',
          style: k.typography.h3.copyWith(color: c.textPrimary),
        ),
        actions: [
          const _SyncStatusButton(),
          IconButton(
            icon: Icon(
              isPrivate
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: isPrivate ? c.brandPrimary : c.textSecondary,
            ),
            tooltip: isPrivate ? 'Mostrar valores' : 'Ocultar valores',
            onPressed: () {
              HapticFeedback.selectionClick();
              unawaited(ref.read(privacyModeProvider.notifier).toggle());
            },
          ),
          const _CaptureReviewBadgeButton(),
          const SizedBox(width: 4),
        ],
      ),
      body: CustomScrollView(
        key: const PageStorageKey<String>('dashboard-scroll'),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildMonthSelector(context, ref, selectedMonth),
                const _NotificationBanner(),
                _buildSummary(
                  context,
                  transactionsAsync,
                  isPrivate: isPrivate,
                  fallback: cachedSnapshot,
                ),
                const MonthlyForecastCard(),
                const MonthlyWrappedBanner(),
                const InsightsCard(),
                const UpcomingBills(),
              ],
            ),
          ),
          if (transactions != null && transactions.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildTransactionsHeader(context, transactions.length),
            ),
          _buildTransactionsSliver(
            context,
            ref,
            transactionsAsync,
            cardsById: cardsById,
            isPrivate: isPrivate,
            fallback: cachedSnapshot,
          ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 108)),
        ],
      ),
    );
  }

  Widget _buildMonthSelector(
    BuildContext context,
    WidgetRef ref,
    DateTime month,
  ) {
    final k = context.kuanto;
    final c = k.colors;

    return Padding(
      padding: EdgeInsets.fromLTRB(k.spacing.lg, k.spacing.xs, k.spacing.lg, k.spacing.sm),
      child: KuantoCard(
        variant: KuantoCardVariant.subtle,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          children: [
            KuantoIconButton(
              icon: Icons.chevron_left_rounded,
              tooltip: 'Mês anterior',
              variant: KuantoIconButtonVariant.ghost,
              size: 36,
              onPressed: () => _changeMonth(ref, -1),
            ),
            Expanded(
              child: Center(
                child: Text(
                  _monthLabel(month),
                  style: k.typography.labelLg.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                  ),
                ),
              ),
            ),
            KuantoIconButton(
              icon: Icons.chevron_right_rounded,
              tooltip: 'Próximo mês',
              variant: KuantoIconButtonVariant.ghost,
              size: 36,
              onPressed: () => _changeMonth(ref, 1),
            ),
          ],
        ),
      ),
    );
  }

  void _changeMonth(WidgetRef ref, int delta) {
    final current = ref.read(selectedMonthProvider);
    ref.read(selectedMonthProvider.notifier).state =
        DateTime(current.year, current.month + delta, 1);
  }

  String _monthLabel(DateTime month) =>
      '${_monthNames[month.month - 1]} ${month.year}';

  Widget _buildSummary(
    BuildContext context,
    AsyncValue<List<Transaction>> transactionsAsync, {
    required bool isPrivate,
    List<Transaction>? fallback,
  }) {
    final k = context.kuanto;
    final c = k.colors;
    final transactions = transactionsAsync.valueOrNull ?? fallback;

    if (transactions == null) {
      if (transactionsAsync.hasError) {
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: k.spacing.lg, vertical: k.spacing.sm),
          child: KuantoCard(
            variant: KuantoCardVariant.bordered,
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: c.expense),
                SizedBox(width: k.spacing.md),
                Expanded(
                  child: Text(
                    'Erro ao carregar resumo: ${transactionsAsync.error}',
                    style: k.typography.bodyMd.copyWith(color: c.expense),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: k.spacing.lg, vertical: k.spacing.sm),
        child: KuantoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const KuantoSkeleton.line(width: 110, height: 14),
              SizedBox(height: k.spacing.sm),
              const KuantoSkeleton.line(width: 210, height: 34),
              SizedBox(height: k.spacing.lg),
              Row(
                children: [
                  const Expanded(child: KuantoSkeleton.card(height: 60)),
                  SizedBox(width: k.spacing.md),
                  const Expanded(child: KuantoSkeleton.card(height: 60)),
                ],
              ),
            ],
          ),
        ),
      );
    }

    var income = 0.0;
    var expense = 0.0;
    for (final transaction in transactions) {
      if (transaction.isExpense) {
        expense += transaction.amount;
      } else {
        income += transaction.amount;
      }
    }
    final balance = income - expense;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: k.spacing.lg, vertical: k.spacing.sm),
      child: KuantoCard(
        variant: KuantoCardVariant.elevated,
        padding: EdgeInsets.all(k.spacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Saldo do mês',
                  style: k.typography.labelLg.copyWith(color: c.textSecondary),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: balance >= 0 ? c.incomeContainer : c.expenseContainer,
                    borderRadius: k.radius.fullBorder,
                  ),
                  child: Text(
                    balance >= 0 ? 'Positivo' : 'Negativo',
                    style: k.typography.caption.copyWith(
                      color: balance >= 0 ? c.income : c.expense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: k.spacing.xs + 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: KuantoMoneyText(
                amount: balance,
                size: KuantoMoneySize.hero,
                tone: balance >= 0
                    ? KuantoMoneyTone.neutral
                    : KuantoMoneyTone.expense,
                isPrivate: isPrivate,
              ),
            ),
            SizedBox(height: k.spacing.lg),
            Row(
              children: [
                Expanded(
                  child: _SummaryMetricTile(
                    label: 'Entradas',
                    amount: income,
                    tone: KuantoMoneyTone.income,
                    icon: Icons.south_west_rounded,
                    accent: c.income,
                    accentBg: c.incomeContainer,
                    isPrivate: isPrivate,
                  ),
                ),
                SizedBox(width: k.spacing.md),
                Expanded(
                  child: _SummaryMetricTile(
                    label: 'Saídas',
                    amount: expense,
                    tone: KuantoMoneyTone.expense,
                    icon: Icons.north_east_rounded,
                    accent: c.expense,
                    accentBg: c.expenseContainer,
                    isPrivate: isPrivate,
                  ),
                ),
              ],
            ),
            const _SparklineSection(),
            _BudgetBarSection(isPrivate: isPrivate),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionsHeader(BuildContext context, int count) {
    final k = context.kuanto;
    final c = k.colors;

    return Padding(
      padding: EdgeInsets.fromLTRB(k.spacing.lg, k.spacing.lg, k.spacing.lg, k.spacing.xs),
      child: KuantoSectionHeader(
        title: 'Lançamentos',
        subtitle: count == 1 ? '1 lançamento no mês' : '$count lançamentos no mês',
        actionLabel: 'Ver tudo',
        onAction: () => context.push(RouteNames.transactions),
      ),
    );
  }

  Widget _buildTransactionsSliver(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<Transaction>> transactionsAsync, {
    required Map<String, CreditCardItem> cardsById,
    required bool isPrivate,
    List<Transaction>? fallback,
  }) {
    final transactions = transactionsAsync.valueOrNull ?? fallback;
    if (transactions == null) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: const [
              KuantoSkeleton.card(height: 64),
              SizedBox(height: 10),
              KuantoSkeleton.card(height: 64),
              SizedBox(height: 10),
              KuantoSkeleton.card(height: 64),
            ],
          ),
        ),
      );
    }
    if (transactions.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: KuantoEmptyState(
          icon: Icons.receipt_long_rounded,
          title: 'Nenhum lançamento neste mês',
          subtitle: 'Toque no botão + abaixo para registrar por voz, NFC-e ou manual.',
          actionLabel: 'Novo lançamento',
          onAction: () => context.push(
            RouteNames.transactionForm,
            extra: {'isEditing': false},
          ),
          compact: true,
        ),
      );
    }
    final entries = CardTransactionGrouper.group(transactions, cardsById: cardsById);
    return SliverList.separated(
      itemCount: entries.length,
      separatorBuilder: (context, _) => Divider(
        height: 1,
        indent: 16,
        endIndent: 16,
        color: context.kuanto.colors.borderSubtle,
      ),
      itemBuilder: (context, index) {
        final entry = entries[index];
        return switch (entry) {
          SingleTransactionEntry(:final transaction) => TransactionTile(
              transaction: transaction,
              isPrivate: isPrivate,
              onTap: () => openTransactionOrReceipt(
                context,
                ref,
                transactionId: transaction.id,
                receiptId: transaction.receiptId,
              ),
              onDelete: () => _confirmDelete(context, ref, transaction),
            ),
          CardGroupEntry() => CardGroupTile(
              entry: entry,
              isPrivate: isPrivate,
              onTap: () => showCardStatementSheet(
                context,
                initialEntry: entry,
                transactionsSelector: (sheetRef) =>
                    sheetRef.watch(monthTransactionsProvider).valueOrNull ??
                    fallback ??
                    const <Transaction>[],
                isPrivate: isPrivate,
                onTapTransaction: (tx) => openTransactionOrReceipt(
                  context,
                  ref,
                  transactionId: tx.id,
                  receiptId: tx.receiptId,
                ),
                onDeleteTransaction: (tx) => _confirmDelete(context, ref, tx),
                onOpenCardDetail: entry.card == null
                    ? null
                    : () => context.push(
                          RouteNames.creditCardDetail,
                          extra: entry.card,
                        ),
              ),
            ),
        };
      },
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Transaction transaction,
  ) async {
    final confirmed = await KuantoDialog.confirm(
      context: context,
      title: 'Excluir transação',
      message: 'Deseja excluir "${transaction.description}"?',
      confirmLabel: 'Excluir',
      isDanger: true,
    );

    if (!confirmed) return;

    await ref
        .read(transactionsRepositoryProvider)
        .deleteTransaction(transaction.id);

    // P0: invalidação consolidada única em vez de 15 chamadas espalhadas.
    invalidateTransactionMutation(ref);

    for (final scope in BudgetScope.values) {
      ref.read(planningRepositoryProvider).checkAndCreateAlertsInBackground(
            month: transaction.date,
            scope: scope,
          );
    }
  }
}

class _SummaryMetricTile extends StatelessWidget {
  const _SummaryMetricTile({
    required this.label,
    required this.amount,
    required this.tone,
    required this.icon,
    required this.accent,
    required this.accentBg,
    required this.isPrivate,
  });

  final String label;
  final double amount;
  final KuantoMoneyTone tone;
  final IconData icon;
  final Color accent;
  final Color accentBg;
  final bool isPrivate;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;

    return Container(
      padding: EdgeInsets.all(k.spacing.md),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: k.radius.mdBorder,
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: accentBg,
                  borderRadius: k.radius.smBorder,
                ),
                child: Icon(icon, size: 14, color: accent),
              ),
              SizedBox(width: k.spacing.xs + 2),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: k.typography.bodySm.copyWith(color: c.textSecondary),
                ),
              ),
            ],
          ),
          SizedBox(height: k.spacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: KuantoMoneyText(
              amount: amount,
              size: KuantoMoneySize.row,
              tone: tone,
              isPrivate: isPrivate,
            ),
          ),
        ],
      ),
    );
  }
}

/// Indicador discreto de status de sincronização/offline na AppBar com retry ao toque (P0).
class _SyncStatusButton extends ConsumerWidget {
  const _SyncStatusButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(syncStatusProvider);
    final c = context.kuanto.colors;

    if (syncState.status == SyncConnectionState.idle) {
      return const SizedBox.shrink();
    }

    final (IconData icon, Color color, String tooltip) =
        switch (syncState.status) {
      SyncConnectionState.syncing => (
          Icons.sync_rounded,
          c.brandPrimary,
          'Sincronizando com a nuvem…',
        ),
      SyncConnectionState.synced => (
          Icons.cloud_done_outlined,
          c.income,
          'Sincronizado — toque para atualizar',
        ),
      SyncConnectionState.offline => (
          Icons.cloud_off_rounded,
          c.warning,
          syncState.message ?? 'Offline — toque para tentar sincronizar',
        ),
      SyncConnectionState.error => (
          Icons.sync_problem_rounded,
          c.expense,
          syncState.message ?? 'Erro na sincronização — toque para tentar novamente',
        ),
      SyncConnectionState.idle => (
          Icons.cloud_queue_rounded,
          c.textSecondary,
          'Sincronizar',
        ),
    };

    return IconButton(
      tooltip: tooltip,
      icon: syncState.status == SyncConnectionState.syncing
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            )
          : Icon(icon, size: 20, color: color),
      onPressed: syncState.status == SyncConnectionState.syncing
          ? null
          : () async {
              HapticFeedback.selectionClick();
              try {
                final outcome = await runFullRestore(ref);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    backgroundColor: outcome.failed > 0 ? c.expense : null,
                    content: Text(
                      outcome.failed > 0
                          ? outcome.summary
                          : outcome.offline
                              ? 'Sem conexão no momento. Dados locais mantidos.'
                              : 'Sincronização concluída.',
                    ),
                  ),
                );
              } catch (_) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Não foi possível sincronizar agora.'),
                  ),
                );
              }
            },
    );
  }
}

class _SparklineSection extends ConsumerWidget {
  const _SparklineSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(recentMonthlyStatsProvider).valueOrNull ??
        const <MonthlyStats>[];
    if (stats.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        Divider(height: 28, color: context.kuanto.colors.borderSubtle),
        BalanceSparkline(stats: stats),
      ],
    );
  }
}

/// Barra compacta e acessível de orçamento do mês (gasto vs planejado).
class _BudgetBarSection extends ConsumerWidget {
  const _BudgetBarSection({required this.isPrivate});

  final bool isPrivate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plan = ref.watch(monthPlanningProvider).valueOrNull;
    final spent = ref.watch(monthSpentTotalProvider).valueOrNull ?? 0.0;
    if (plan == null || plan.monthlyBudget <= 0) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: _BudgetBar(
        spent: spent,
        budget: plan.monthlyBudget,
        isPrivate: isPrivate,
      ),
    );
  }
}

class _BudgetBar extends StatelessWidget {
  const _BudgetBar({
    required this.spent,
    required this.budget,
    required this.isPrivate,
  });

  final double spent;
  final double budget;
  final bool isPrivate;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final progress = budget <= 0 ? 0.0 : spent / budget;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Orçamento do mês',
              style: k.typography.labelMd.copyWith(color: c.textSecondary),
            ),
            Text(
              isPrivate
                  ? 'R\$ ••••• / R\$ •••••'
                  : '${CurrencyFormatter.format(spent)} / ${CurrencyFormatter.format(budget)}',
              style: k.typography.labelMd.copyWith(
                color: c.textPrimary,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SizedBox(height: k.spacing.sm),
        KuantoProgressBar(
          progress: progress,
          showPercentage: true,
          showStatusLabel: true,
        ),
      ],
    );
  }
}

/// Botão da AppBar que leva para revisão de capturas quando há pendentes.
class _CaptureReviewBadgeButton extends ConsumerWidget {
  const _CaptureReviewBadgeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final countAsync = ref.watch(pendingCapturesCountProvider);
    final count = countAsync.valueOrNull ?? 0;

    return IconButton(
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(
            Icons.fact_check_outlined,
            color: context.kuanto.colors.textSecondary,
          ),
          if (count > 0)
            Positioned(
              right: -6,
              top: -4,
              child: KuantoBadge(count: count),
            ),
        ],
      ),
      tooltip: 'Capturas pendentes',
      onPressed: () => context.push(RouteNames.captureReview),
    );
  }
}

/// Aviso visível quando o sistema bloqueia as notificações.
class _NotificationBanner extends ConsumerWidget {
  const _NotificationBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final permissions = ref.watch(notificationPermissionsProvider).valueOrNull;
    if (permissions == null || permissions.canNotify) {
      return const SizedBox.shrink();
    }

    final k = context.kuanto;
    final c = k.colors;

    return Padding(
      padding: EdgeInsets.fromLTRB(k.spacing.lg, 0, k.spacing.lg, k.spacing.sm),
      child: Material(
        color: c.warningContainer,
        borderRadius: k.radius.mdBorder,
        child: InkWell(
          borderRadius: k.radius.mdBorder,
          onTap: () async {
            final result =
                await NotificationPermissionService.instance.request();
            ref.invalidate(notificationPermissionsProvider);
            if (result.canNotify) {
              unawaited(
                TransactionReminderService.instance
                    .syncAllFromDatabase(db.AppDatabase()),
              );
            } else {
              await NotificationPermissionService.instance.openSystemSettings();
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_off_outlined,
                  color: c.warning,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Notificações bloqueadas. Toque para ativar lembretes e alertas.',
                    style: k.typography.bodySm.copyWith(color: c.textPrimary),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: c.warning),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
