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

/// Início estilo app de banco: saldo, contas, orçamento do mês, próximos
/// vencimentos, últimas movimentações e reserva/meta.
class HomeNovoPage extends ConsumerWidget {
  const HomeNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.kuanto.colors;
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

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(transactionsListProvider);
          await ref.read(novoDataProvider.notifier).refresh();
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 96),
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [c.brandPrimary, const Color(0xFF1D4ED8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(28),
                ),
              ),
              padding: EdgeInsets.fromLTRB(
                20,
                MediaQuery.of(context).padding.top + 16,
                20,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Olá, ${user?.username ?? novo.couple.meName}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: isPrivate
                            ? 'Mostrar valores'
                            : 'Ocultar valores',
                        onPressed: () =>
                            ref.read(privacyModeProvider.notifier).toggle(),
                        icon: Icon(
                          isPrivate
                              ? Icons.visibility_off_rounded
                              : Icons.visibility_rounded,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'Saldo total nas contas',
                    style: TextStyle(color: Colors.white70),
                  ),
                  Text(
                    hasAccounts ? show(accountsTotal) : show(totals.balance),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    hasAccounts
                        ? '${novo.activeAccounts.length} conta(s) • ${monthLabel(now)}'
                        : 'Saldo do mês (cadastre uma conta em Mais > Contas)',
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _HeaderStat(
                        label: 'Entradas do mês',
                        value: show(totals.income),
                        icon: Icons.arrow_downward_rounded,
                      ),
                      const SizedBox(width: 12),
                      _HeaderStat(
                        label: 'Saídas do mês',
                        value: show(totals.expense),
                        icon: Icons.arrow_upward_rounded,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (hasAccounts) ...[
              NovoSectionTitle(
                'Minhas contas',
                actionLabel: 'Ver todas',
                onAction: () => context.push(RouteNames.novoAccounts),
              ),
              SizedBox(
                height: 104,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: novo.activeAccounts.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final account = novo.activeAccounts[i];
                    final balance = accountBalance(account, transactions, novo);
                    return InkWell(
                      onTap: () => context.push(RouteNames.novoAccounts),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        width: 190,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: c.surface1,
                          border: Border.all(color: c.borderSubtle),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  accountIcon(account.type),
                                  color: Color(account.color),
                                  size: 20,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    account.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              show(balance),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              account.typeLabel,
                              style: TextStyle(color: c.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
            NovoSectionTitle(
              'Orçamento do mês',
              actionLabel: 'Planejar',
              onAction: () => context.push(RouteNames.novoBudgets),
            ),
            Card(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: plan == null || plan.monthlyBudget <= 0
                    ? const Text(
                        'Sem orçamento definido para este mês. '
                        'Toque em Planejar para montar o seu.',
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${show(spent)} de ${show(plan.monthlyBudget)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                '${(spent / plan.monthlyBudget * 100).clamp(0, 999).toStringAsFixed(0)}%',
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            value: (spent / plan.monthlyBudget).clamp(0.0, 1.0),
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            spent > plan.monthlyBudget
                                ? 'Passou ${show(spent - plan.monthlyBudget)} do orçamento.'
                                : 'Ainda dá para gastar ${show(plan.monthlyBudget - spent)}.',
                            style: TextStyle(color: c.textSecondary),
                          ),
                        ],
                      ),
              ),
            ),
            NovoSectionTitle(
              'Próximos vencimentos',
              actionLabel: 'Agenda',
              onAction: () => context.push(RouteNames.novoFixedBills),
            ),
            if (upcoming.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('Nada vencendo por aqui.'),
              )
            else
              for (final item in upcoming.take(5))
                ListTile(
                  leading: const Icon(Icons.event_rounded),
                  title: Text(item.title),
                  subtitle: Text(dayLabel(item.date)),
                  trailing: item.amount > 0
                      ? Text(
                          show(item.amount),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        )
                      : null,
                ),
            NovoSectionTitle(
              'Reserva e metas',
              actionLabel: 'Ver',
              onAction: () => context.push(RouteNames.goals),
            ),
            if (goals.isEmpty && vaults.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text('Nenhuma meta ou cofre ainda.'),
              )
            else ...[
              for (final goal in goals.take(3))
                ListTile(
                  leading: Icon(Icons.flag_rounded, color: Color(goal.color)),
                  title: Text(goal.name),
                  subtitle: LinearProgressIndicator(
                    value: goal.targetAmount <= 0
                        ? 0
                        : (goal.savedAmount / goal.targetAmount).clamp(
                            0.0,
                            1.0,
                          ),
                  ),
                  trailing: Text(
                    '${show(goal.savedAmount)} / ${show(goal.targetAmount)}',
                  ),
                ),
              for (final vault in vaults.take(3))
                ListTile(
                  leading: const Icon(Icons.savings_rounded),
                  title: Text(vault.name),
                  subtitle: Text(vault.isShared ? 'Cofre do casal' : 'Cofre'),
                  trailing: Text(show(vault.totalSaved)),
                  onTap: () => context.push('/vaults/${vault.id}'),
                ),
            ],
            NovoSectionTitle(
              'Últimas movimentações',
              actionLabel: 'Extrato',
              onAction: () => ref.read(bottomNavIndexProvider.notifier).state =
                  AppTab.extrato,
            ),
            if (recent.isEmpty)
              const NovoEmpty(
                icon: Icons.receipt_long_rounded,
                title: 'Nenhuma movimentação ainda',
                subtitle: 'Toque no + para lançar a primeira.',
              )
            else
              for (final tx in recent.take(8))
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: c.brandPrimaryContainer,
                    child: Icon(
                      categoryIcon(
                        categoryById[tx.categoryId]?.icon ?? 'category',
                      ),
                      color: c.brandPrimary,
                      size: 20,
                    ),
                  ),
                  title: Text(tx.description),
                  subtitle: Text(
                    '${dayLabel(tx.date)}'
                    '${categoryById[tx.categoryId] != null ? ' • ${categoryById[tx.categoryId]!.name}' : ''}'
                    '${tx.isPaid ? '' : ' • pendente'}',
                  ),
                  trailing: Text(
                    isPrivate
                        ? '••••'
                        : signedMoney(tx.isExpense ? -tx.amount : tx.amount),
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: tx.isExpense ? c.expense : c.income,
                    ),
                  ),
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

class _HeaderStat extends StatelessWidget {
  const _HeaderStat({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.16),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Colors.white, size: 16),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
