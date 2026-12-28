import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/recurring/models/recurring_models.dart';
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/recurring/utils/recurring_dates.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    hide RecurringTransaction;
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

/// Contas fixas + agenda/calendário do mês, marcar pago e pausar.
///
/// Junta recorrentes, faturas de cartão (dia de vencimento) e parcelas de
/// dívida. Marcar pago numa recorrente lança a despesa/receita real e avança
/// o próximo vencimento.
class FixedBillsNovoPage extends ConsumerStatefulWidget {
  const FixedBillsNovoPage({super.key});

  @override
  ConsumerState<FixedBillsNovoPage> createState() => _FixedBillsNovoPageState();
}

class _FixedBillsNovoPageState extends ConsumerState<FixedBillsNovoPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);

  @override
  Widget build(BuildContext context) {
    final c = context.kuanto.colors;
    final recurring = ref.watch(recurringListProvider).valueOrNull ?? const [];
    final cards = ref.watch(creditCardsProvider).valueOrNull ?? const [];
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final now = DateTime.now();

    final agenda =
        <({String title, DateTime date, double amount, String kind})>[
          for (final r in recurring)
            if (r.isActive)
              (
                title: r.description,
                date: _inMonth(r.dayOfMonth, _month),
                amount: r.type == 'expense' ? -r.amount : r.amount,
                kind: 'recurring',
              ),
          for (final card in cards)
            if (card.isActive)
              (
                title: 'Fatura ${card.name}',
                date: _inMonth(card.dueDay, _month),
                amount: 0.0,
                kind: 'card',
              ),
          for (final debt in novo.activeDebts)
            if (!debt.isSettled)
              (
                title: debt.name,
                date: _inMonth(debt.dueDay, _month),
                amount: -debt.installmentAmount,
                kind: 'debt',
              ),
        ]..sort((a, b) => a.date.compareTo(b.date));

    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final firstWeekday = DateTime(_month.year, _month.month, 1).weekday % 7;
    final dueDays = {for (final item in agenda) item.date.day};

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contas fixas e agenda'),
        actions: [
          IconButton(
            tooltip: 'Nova conta fixa',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => context.push(RouteNames.recurringForm),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month - 1, 1),
                  ),
                ),
                Expanded(
                  child: Text(
                    monthLabel(_month),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => setState(
                    () => _month = DateTime(_month.year, _month.month + 1, 1),
                  ),
                ),
              ],
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
                itemCount: firstWeekday + daysInMonth,
                itemBuilder: (context, index) {
                  if (index < firstWeekday) return const SizedBox.shrink();
                  final day = index - firstWeekday + 1;
                  final isToday =
                      now.year == _month.year &&
                      now.month == _month.month &&
                      now.day == day;
                  final hasDue = dueDays.contains(day);
                  return Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isToday
                          ? c.brandPrimary
                          : hasDue
                          ? c.brandPrimaryContainer
                          : Colors.transparent,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$day',
                      style: TextStyle(
                        color: isToday ? Colors.white : null,
                        fontWeight: hasDue || isToday ? FontWeight.w800 : null,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const NovoSectionTitle('Vencimentos do mês'),
          if (agenda.isEmpty)
            const NovoEmpty(
              icon: Icons.event_available_outlined,
              title: 'Nenhum vencimento neste mês',
              subtitle: 'Quando houver conta fixa, fatura ou parcela, '
                  'ela aparece aqui.',
            )
          else
            for (final item in agenda)
              ListTile(
                leading: Icon(
                  item.kind == 'card'
                      ? Icons.credit_card_rounded
                      : item.kind == 'debt'
                      ? Icons.credit_score_rounded
                      : Icons.event_repeat_rounded,
                ),
                title: Text(item.title),
                subtitle: Text(dayLabel(item.date)),
                trailing: item.amount == 0
                    ? null
                    : Text(
                        signedMoney(item.amount),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: item.amount < 0 ? c.expense : c.income,
                        ),
                      ),
                onTap: item.kind == 'card'
                    ? () => context.push(RouteNames.creditCards)
                    : item.kind == 'debt'
                    ? () => context.push(RouteNames.novoDebts)
                    : null,
              ),
          NovoSectionTitle(
            'Contas fixas',
            actionLabel: 'Nova',
            onAction: () => context.push(RouteNames.recurringForm),
          ),
          if (recurring.isEmpty)
            NovoEmpty(
              icon: Icons.event_repeat_rounded,
              title: 'Nenhuma conta fixa ainda',
              subtitle: 'Aluguel, internet, assinaturas e salário recorrente entram aqui.',
              actionLabel: 'Cadastrar conta fixa',
              onAction: () => context.push(RouteNames.recurringForm),
            )
          else
            for (final r in recurring)
              Card(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.description,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${money(r.amount)} • dia ${r.dayOfMonth} • '
                              '${r.frequency == 'monthly' ? 'mensal' : r.frequency}'
                              '${r.isActive ? '' : ' • pausada'}',
                              style: TextStyle(color: c.textSecondary),
                            ),
                            Text(
                              'Próximo: ${dayLabel(r.nextDueDate)}',
                              style: TextStyle(color: c.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      if (r.isActive)
                        TextButton.icon(
                          onPressed: () => _markPaid(context, r),
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          label: const Text('Paguei'),
                        ),
                      PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'edit') {
                            await context.push(
                              RouteNames.recurringForm,
                              extra: {'id': r.id, 'isEditing': true},
                            );
                          } else if (value == 'pause') {
                            await ref
                                .read(recurringListProvider.notifier)
                                .updateRecurring(
                                  r.copyWith(isActive: !r.isActive),
                                );
                            if (context.mounted) {
                              novoSnack(
                                context,
                                r.isActive
                                    ? 'Conta fixa pausada.'
                                    : 'Conta fixa retomada.',
                              );
                            }
                          } else if (value == 'delete') {
                            final ok = await novoConfirm(
                              context,
                              title: 'Excluir conta fixa?',
                              message:
                                  '"${r.description}" deixará de se repetir.',
                              confirmLabel: 'Excluir',
                            );
                            if (ok) {
                              await ref
                                  .read(recurringListProvider.notifier)
                                  .deleteRecurring(r.id);
                            }
                          }
                        },
                        itemBuilder: (context) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('Editar'),
                          ),
                          PopupMenuItem(
                            value: 'pause',
                            child: Text(r.isActive ? 'Pausar' : 'Retomar'),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Excluir'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  DateTime _inMonth(int day, DateTime month) {
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(month.year, month.month, day > lastDay ? lastDay : day);
  }

  Future<void> _markPaid(BuildContext context, RecurringTransaction r) async {
    final now = DateTime.now();
    final created = await ref
        .read(transactionsRepositoryProvider)
        .createTransaction(
          Transaction(
            id: const Uuid().v4(),
            userId: ref.read(currentUserProvider)?.id ?? 'guest',
            amount: r.amount,
            description: r.description,
            date: now,
            categoryId: r.categoryId,
            creditCardId: r.creditCardId,
            paymentMethod: r.creditCardId != null
                ? PaymentMethods.creditCard
                : PaymentMethods.pix,
            isExpense: r.type == 'expense',
            isPaid: true,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await ref
        .read(recurringListProvider.notifier)
        .updateRecurring(
          r.copyWith(
            lastGeneratedAt: now,
            nextDueDate: RecurringDates.nextDue(
              now,
              r.frequency,
              preferredDay: r.dayOfMonth,
            ),
          ),
        );
    invalidateTransactionMutation(ref);
    if (context.mounted) {
      novoSnack(context, '${created.first.description} marcado como pago.');
    }
  }
}
