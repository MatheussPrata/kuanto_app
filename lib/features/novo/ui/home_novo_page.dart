import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/categories/utils/category_icons.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/dashboard/provider/privacy_mode_provider.dart';
import 'package:kuanto_app/features/goals/provider/goals_provider.dart';
import 'package:kuanto_app/features/navigation/provider/navigation_provider.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/novo/models/novo_calculators.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/vaults/provider/vaults_provider.dart';

/// Inicio estilo app de banco (desenho aprovado): cabecalho com avatar,
/// saldo direto no fundo, atalhos, contas, acerto do casal, orcamento,
/// proximos vencimentos, reserva e ultimas movimentacoes.
class HomeNovoPage extends ConsumerWidget {
  const HomeNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final k = context.kuanto;
    final c = k.colors;
    final user = ref.watch(currentUserProvider);
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final transactions =
        ref.watch(transactionsListProvider).valueOrNull ??
        const <Transaction>[];
    final now = DateTime.now();
    final totals = monthTotals(transactions, now);
    final accountsTotal = totalAccountsBalance(transactions, novo);
    final hasAccounts = novo.activeAccounts.isNotEmpty;
    final plan = ref.watch(monthPlanningProvider).valueOrNull;
    final spent = ref.watch(monthSpentTotalProvider).valueOrNull ?? 0;
    final recurring = ref.watch(recurringListProvider).valueOrNull ?? const [];
    final cards = ref.watch(creditCardsProvider).valueOrNull ?? const [];
    final goals = ref.watch(goalsProvider).valueOrNull ?? const [];
    final vaults = ref.watch(vaultsListProvider).valueOrNull ?? const [];
    final categories =
        ref.watch(categoriesListProvider).valueOrNull ?? const [];
    final categoryById = {for (final cat in categories) cat.id: cat};
    final isPrivate = ref.watch(privacyModeProvider);
    final meName = novo.couple.meName.isNotEmpty
        ? novo.couple.meName
        : (user?.username ?? 'Você');
    final calc = coupleSettlement(transactions, novo, now);
    final net = calc.netPartnerOwesMe;

    String show(double v) => isPrivate ? 'R\$ ••••' : money(v);

    final upcoming = <({String title, DateTime date, double amount})>[
      for (final r in recurring)
        if (r.isActive && r.type == 'expense')
          (title: r.description, date: r.nextDueDate, amount: r.amount),
      for (final card in cards)
        if (card.isActive)
          (
            title: 'Fatura ${card.name}',
            date: _nextDayOfMonth(now, card.dueDay),
            amount: 0.0,
          ),
      for (final debt in novo.activeDebts)
        if (!debt.isSettled)
          (
            title: debt.name,
            date: debt.nextDueDate(now),
            amount: debt.installmentAmount,
          ),
      for (final tx in transactions)
        if (!tx.isPaid && tx.isExpense && !tx.date.isBefore(now))
          (title: tx.description, date: tx.date, amount: tx.amount),
    ]..sort((a, b) => a.date.compareTo(b.date));

    final recent = [...transactions]..sort((a, b) => b.date.compareTo(a.date));

    void goTab(int tab) =>
        ref.read(bottomNavIndexProvider.notifier).state = tab;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(transactionsListProvider);
          await ref.read(novoDataProvider.notifier).refresh();
        },
        child: ListView(
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top + 14,
            bottom: 32,
          ),
          children: [
            // Cabecalho: avatar, ola, mes e privacidade.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  NovoAvatar(name: meName, color: c.coupleAccent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Olá, $meName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: k.typography.h3.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          monthLabel(now),
                          style: k.typography.bodySm.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: isPrivate ? 'Mostrar valores' : 'Ocultar valores',
                    onPressed: () =>
                        ref.read(privacyModeProvider.notifier).toggle(),
                    style: IconButton.styleFrom(
                      backgroundColor: c.surface2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(
                      isPrivate
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: c.brandPrimary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 26),
            // Saldo direto no fundo, sem cartao atras.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasAccounts ? 'Saldo total nas contas' : 'Saldo do mês',
                    style: k.typography.bodyMd.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    show(hasAccounts ? accountsTotal : totals.balance),
                    style: k.typography.moneyHero.copyWith(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        totals.balance >= 0
                            ? Icons.arrow_drop_up_rounded
                            : Icons.arrow_drop_down_rounded,
                        size: 20,
                        color: totals.balance >= 0 ? c.brandPrimary : c.expense,
                      ),
                      Text(
                        '${show(totals.balance.abs())} este mês',
                        style: k.typography.bodyMd.copyWith(
                          color: totals.balance >= 0
                              ? c.brandPrimary
                              : c.expense,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            // Atalhos.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Shortcut(
                    icon: Icons.swap_horiz_rounded,
                    label: 'Transferir',
                    onTap: () => context.push(RouteNames.novoAccounts),
                  ),
                  _Shortcut(
                    icon: Icons.receipt_long_outlined,
                    label: 'Pagar',
                    onTap: () => context.push(RouteNames.novoFixedBills),
                  ),
                  _Shortcut(
                    icon: Icons.flag_outlined,
                    label: 'Metas',
                    onTap: () => context.push(RouteNames.goals),
                  ),
                  _Shortcut(
                    icon: Icons.grid_view_outlined,
                    label: 'Mais',
                    onTap: () => goTab(AppTab.more),
                  ),
                ],
              ),
            ),
            // Contas.
            NovoSectionTitle(
              'Minhas contas',
              actionLabel: 'Ver todas',
              onAction: () => context.push(RouteNames.novoAccounts),
            ),
            if (!hasAccounts)
              NovoEmpty(
                icon: Icons.account_balance_outlined,
                title: 'Nenhuma conta cadastrada',
                subtitle:
                    'Cadastre suas contas para ver o saldo real de cada uma.',
                actionLabel: 'Cadastrar conta',
                onAction: () => context.push(RouteNames.novoAccounts),
              )
            else
              for (final account in novo.activeAccounts)
                _Row(
                  icon: accountIcon(account.type),
                  title: account.name,
                  subtitle: account.typeLabel,
                  value: show(accountBalance(account, transactions, novo)),
                  onTap: () => context.push(RouteNames.novoAccounts),
                ),
            // Acerto do casal.
            NovoSectionTitle(
              'Acerto do casal',
              actionLabel: 'Detalhes',
              onAction: () => goTab(AppTab.casal),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: InkWell(
                onTap: () => goTab(AppTab.casal),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: c.surface1,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: c.borderSubtle.withAlpha(140)),
                  ),
                  child: Row(
                    children: [
                      NovoAvatar(
                        name: novo.couple.partnerName,
                        color: c.coupleAccent,
                        size: 42,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              net.abs() < 0.005
                                  ? 'Tudo acertado por aqui'
                                  : net > 0
                                  ? '${novo.couple.partnerName} deve pra você'
                                  : 'Você deve pra ${novo.couple.partnerName}',
                              style: k.typography.bodyLg.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Gastos compartilhados de '
                              '${monthNamesPt[now.month - 1]}',
                              style: k.typography.bodySm.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        show(net.abs()),
                        style: k.typography.moneyCard.copyWith(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.coupleAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Orcamento.
            NovoSectionTitle(
              'Orçamento do mês',
              actionLabel: 'Planejar',
              onAction: () => context.push(RouteNames.novoBudgets),
            ),
            if (plan == null || plan.monthlyBudget <= 0)
              NovoEmpty(
                icon: Icons.pie_chart_outline_rounded,
                title: 'Sem orçamento neste mês',
                subtitle:
                    'Monte um limite para acompanhar quanto ainda dá '
                    'para gastar.',
                actionLabel: 'Planejar orçamento',
                onAction: () => context.push(RouteNames.novoBudgets),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${show(spent)} de ${show(plan.monthlyBudget)}',
                            style: k.typography.bodyMd.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          '${(spent / plan.monthlyBudget * 100).clamp(0, 999).toStringAsFixed(0)}%',
                          style: k.typography.bodyMd.copyWith(
                            color: spent > plan.monthlyBudget
                                ? c.expense
                                : c.brandPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (spent / plan.monthlyBudget).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: c.surface2,
                        color: spent > plan.monthlyBudget
                            ? c.expense
                            : c.brandPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      spent > plan.monthlyBudget
                          ? 'Passou ${show(spent - plan.monthlyBudget)} do orçamento.'
                          : 'Ainda dá para gastar ${show(plan.monthlyBudget - spent)}.',
                      style: k.typography.bodySm.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            // Vencimentos.
            NovoSectionTitle(
              'Próximos vencimentos',
              actionLabel: 'Agenda',
              onAction: () => context.push(RouteNames.novoFixedBills),
            ),
            if (upcoming.isEmpty)
              const NovoEmpty(
                icon: Icons.event_available_outlined,
                title: 'Nada vencendo por aqui',
                subtitle:
                    'Contas fixas, faturas e parcelas aparecem aqui '
                    'antes de vencer.',
              )
            else
              for (final item in upcoming.take(5))
                _Row(
                  icon: Icons.event_outlined,
                  title: item.title,
                  subtitle: dayLabel(item.date),
                  value: item.amount > 0 ? show(item.amount) : null,
                  valueColor: c.warning,
                  onTap: () => context.push(RouteNames.novoFixedBills),
                ),
            // Reserva e metas.
            NovoSectionTitle(
              'Reserva e metas',
              actionLabel: 'Ver',
              onAction: () => context.push(RouteNames.goals),
            ),
            if (goals.isEmpty && vaults.isEmpty)
              NovoEmpty(
                icon: Icons.savings_outlined,
                title: 'Nenhuma meta ou cofre ainda',
                subtitle:
                    'Guarde para um objetivo e acompanhe o progresso '
                    'daqui.',
                actionLabel: 'Criar meta',
                onAction: () => context.push(RouteNames.goals),
              )
            else ...[
              for (final goal in goals.take(3))
                _Row(
                  icon: Icons.flag_outlined,
                  title: goal.name,
                  subtitle:
                      '${show(goal.savedAmount)} de ${show(goal.targetAmount)}',
                  value: goal.targetAmount <= 0
                      ? null
                      : '${(goal.savedAmount / goal.targetAmount * 100).clamp(0, 999).toStringAsFixed(0)}%',
                  onTap: () => context.push(RouteNames.goals),
                ),
              for (final vault in vaults.take(3))
                _Row(
                  icon: Icons.savings_outlined,
                  title: vault.name,
                  subtitle: vault.isShared ? 'Cofre do casal' : 'Cofre',
                  value: show(vault.totalSaved),
                  onTap: () => context.push('/vaults/${vault.id}'),
                ),
            ],
            // Movimentacoes.
            NovoSectionTitle(
              'Últimas movimentações',
              actionLabel: 'Extrato',
              onAction: () => goTab(AppTab.extrato),
            ),
            if (recent.isEmpty)
              const NovoEmpty(
                icon: Icons.receipt_long_outlined,
                title: 'Nenhuma movimentação ainda',
                subtitle: 'Toque no + para lançar a primeira.',
              )
            else
              for (final tx in recent.take(8))
                _Row(
                  icon: categoryIcon(
                    categoryById[tx.categoryId]?.icon ?? 'category',
                  ),
                  title: tx.description,
                  subtitle:
                      '${dayLabel(tx.date)}'
                      '${categoryById[tx.categoryId] != null ? ' • ${categoryById[tx.categoryId]!.name}' : ''}'
                      '${tx.isPaid ? '' : ' • pendente'}',
                  value: isPrivate
                      ? '••••'
                      : signedMoney(tx.isExpense ? -tx.amount : tx.amount),
                  valueColor: tx.isExpense ? c.textPrimary : c.brandPrimary,
                  onTap: () => context.push(
                    RouteNames.transactionForm,
                    extra: {'id': tx.id, 'isEditing': true},
                  ),
                ),
          ],
        ),
      ),
    );
  }

  DateTime _nextDayOfMonth(DateTime from, int day) {
    final lastDay = DateTime(from.year, from.month + 1, 0).day;
    final candidate = DateTime(
      from.year,
      from.month,
      day > lastDay ? lastDay : day,
    );
    if (!candidate.isBefore(DateTime(from.year, from.month, from.day))) {
      return candidate;
    }
    final nextLast = DateTime(from.year, from.month + 2, 0).day;
    return DateTime(from.year, from.month + 1, day > nextLast ? nextLast : day);
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: c.surface2,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: c.brandPrimary, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: k.typography.bodySm.copyWith(color: c.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.value,
    this.valueColor,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? value;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 7, 24, 7),
        child: Row(
          children: [
            NovoIconBox(icon: icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: k.typography.bodyLg.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: k.typography.bodySm.copyWith(color: c.textSecondary),
                  ),
                ],
              ),
            ),
            if (value != null)
              Text(
                value!,
                style: k.typography.moneyRow.copyWith(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? c.textPrimary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
