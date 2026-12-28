import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/goals/provider/goals_provider.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/novo/models/novo_calculators.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/sharing/provider/sharing_provider.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/vaults/provider/vaults_provider.dart';

/// Casal: dois perfis, compartilhado/individual, quem pagou, divisão,
/// saldo de acerto do mês + registrar acerto, orçamento da casa e metas
/// conjuntas.
class CasalNovoPage extends ConsumerStatefulWidget {
  const CasalNovoPage({super.key});

  @override
  ConsumerState<CasalNovoPage> createState() => _CasalNovoPageState();
}

class _CasalNovoPageState extends ConsumerState<CasalNovoPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String _filter = 'shared'; // shared | individual | all

  @override
  Widget build(BuildContext context) {
    final c = context.kuanto.colors;
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final transactions =
        ref.watch(transactionsListProvider).valueOrNull ??
        const <Transaction>[];
    final user = ref.watch(currentUserProvider);
    final connection = ref.watch(sharingConnectionProvider).valueOrNull;
    final categories =
        ref.watch(categoriesListProvider).valueOrNull ?? const [];
    final categoryById = {for (final cat in categories) cat.id: cat};
    final goals = ref.watch(goalsProvider).valueOrNull ?? const [];
    final vaults = ref.watch(vaultsListProvider).valueOrNull ?? const [];
    final sharedVaults = vaults.where((v) => v.isShared).toList();

    final calc = coupleSettlement(transactions, novo, _month);
    final net = calc.netPartnerOwesMe;
    final monthTx = transactions.where(
      (tx) => tx.date.year == _month.year && tx.date.month == _month.month,
    );
    final visible = monthTx.where((tx) {
      final shared = novo.txExtras[tx.id]?.shared ?? false;
      return switch (_filter) {
        'shared' => shared,
        'individual' => !shared,
        _ => true,
      };
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
    final settlements =
        novo.settlements.where((s) => s.month == monthKeyOf(_month)).toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Casal'),
        actions: [
          IconButton(
            tooltip: 'Compartilhamento',
            icon: const Icon(Icons.people_alt_rounded),
            onPressed: () => context.push(RouteNames.sharing),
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
                _ProfileCard(
                  name: novo.couple.meName,
                  subtitle: user?.username ?? 'Você',
                  paid: calc.mePaid,
                  share: calc.meShare,
                  color: c.brandPrimary,
                ),
                const SizedBox(width: 12),
                _ProfileCard(
                  name: novo.couple.partnerName,
                  subtitle: connection?.partnerUsername ?? 'Sem conexão ainda',
                  paid: calc.partnerPaid,
                  share: calc.partnerShare,
                  color: c.coupleAccent,
                ),
              ],
            ),
          ),
          if (connection == null)
            Card(
              margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: ListTile(
                leading: const Icon(Icons.link_rounded),
                title: const Text('Conectar o aparelho do casal'),
                subtitle: const Text(
                  'O acerto já funciona neste aparelho. Conectando, os '
                  'lançamentos compartilhados aparecem nos dois.',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push(RouteNames.sharing),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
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
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            color: c.coupleContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Acerto de ${monthLabel(_month)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    calc.sharedTotal <= 0
                        ? 'Nenhum gasto compartilhado neste mês.'
                        : net.abs() < 0.01
                        ? 'Tudo acertado. Ninguém deve nada.'
                        : net > 0
                        ? '${novo.couple.partnerName} deve '
                              '${money(net)} para ${novo.couple.meName}.'
                        : '${novo.couple.meName} deve '
                              '${money(net.abs())} para '
                              '${novo.couple.partnerName}.',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Compartilhado no mês: ${money(calc.sharedTotal)} • '
                    '${novo.couple.meName} pagou ${money(calc.mePaid)} • '
                    '${novo.couple.partnerName} pagou ${money(calc.partnerPaid)}',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _registerSettlement(context, novo, net),
                    icon: const Icon(Icons.handshake_rounded),
                    label: const Text('Registrar acerto'),
                  ),
                ],
              ),
            ),
          ),
          if (settlements.isNotEmpty) ...[
            const NovoSectionTitle('Acertos registrados'),
            for (final s in settlements)
              ListTile(
                leading: const Icon(Icons.handshake_rounded),
                title: Text(
                  '${novo.couple.nameOf(s.fromPerson)} → '
                  '${novo.couple.nameOf(s.toPerson)}',
                ),
                subtitle: Text(
                  '${dayLabel(s.date)}${s.note.isEmpty ? '' : ' • ${s.note}'}',
                ),
                trailing: Text(
                  money(s.amount),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                onLongPress: () async {
                  final ok = await novoConfirm(
                    context,
                    title: 'Excluir acerto?',
                    message: 'O saldo do mês volta a contar esse valor.',
                    confirmLabel: 'Excluir',
                  );
                  if (ok && context.mounted) {
                    await ref
                        .read(novoDataProvider.notifier)
                        .deleteSettlement(s.id);
                  }
                },
              ),
          ],
          NovoSectionTitle(
            'Orçamento da casa',
            actionLabel: 'Planejar casal',
            onAction: () {
              ref.read(selectedBudgetScopeProvider.notifier).state =
                  BudgetScope.couple;
              ref.read(selectedPlanMonthProvider.notifier).state = _month;
              context.push(RouteNames.novoBudgets);
            },
          ),
          _HouseBudgetCard(month: _month),
          NovoSectionTitle(
            'Metas conjuntas',
            actionLabel: 'Metas e cofres',
            onAction: () => context.push(RouteNames.goals),
          ),
          if (goals.isEmpty && sharedVaults.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('Nenhuma meta conjunta ou cofre do casal ainda. '
                  'Crie uma meta para guardar a dois.'),
            )
          else ...[
            for (final goal in goals.take(4))
              ListTile(
                leading: Icon(Icons.flag_rounded, color: Color(goal.color)),
                title: Text(goal.name),
                subtitle: LinearProgressIndicator(
                  value: goal.targetAmount <= 0
                      ? 0
                      : (goal.savedAmount / goal.targetAmount).clamp(0.0, 1.0),
                ),
                trailing: Text(
                  '${money(goal.savedAmount)} / ${money(goal.targetAmount)}',
                ),
              ),
            for (final vault in sharedVaults)
              ListTile(
                leading: const Icon(Icons.savings_rounded),
                title: Text(vault.name),
                subtitle: const Text('Cofre do casal'),
                trailing: Text(money(vault.totalSaved)),
                onTap: () => context.push('/vaults/${vault.id}'),
              ),
          ],
          const NovoSectionTitle('Lançamentos do mês'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'shared', label: Text('Compartilhado')),
                ButtonSegment(value: 'individual', label: Text('Individual')),
                ButtonSegment(value: 'all', label: Text('Todos')),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.first),
            ),
          ),
          const SizedBox(height: 8),
          if (visible.isEmpty)
            const NovoEmpty(
              icon: Icons.people_outline_rounded,
              title: 'Nada neste filtro',
              subtitle: 'Marque "Compartilhado com o casal" ao lançar para entrar no acerto.',
            )
          else
            for (final tx in visible.take(30))
              ListTile(
                title: Text(tx.description),
                subtitle: Text(
                  [
                    dayLabel(tx.date),
                    if (categoryById[tx.categoryId] != null)
                      categoryById[tx.categoryId]!.name,
                    '${novo.couple.nameOf(novo.txExtras[tx.id]?.paidBy ?? 'me')} pagou',
                    if (novo.txExtras[tx.id]?.shared ?? false)
                      'divisão ${novo.txExtras[tx.id]!.splitPercentMe.toStringAsFixed(0)}/${(100 - novo.txExtras[tx.id]!.splitPercentMe).toStringAsFixed(0)}',
                  ].join(' • '),
                ),
                trailing: Text(
                  signedMoney(tx.isExpense ? -tx.amount : tx.amount),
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
    );
  }

  Future<void> _registerSettlement(
    BuildContext context,
    NovoData novo,
    double net,
  ) async {
    final amountController = TextEditingController(
      text: net.abs() < 0.01 ? '' : NovoMoneyField.initial(net.abs()),
    );
    final noteController = TextEditingController();
    var fromPerson = net >= 0 ? 'partner' : 'me';
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.of(context).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Registrar acerto',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              PersonSelector(
                couple: novo.couple,
                value: fromPerson,
                label: 'Quem pagou o acerto',
                onChanged: (v) => setSheetState(() => fromPerson = v),
              ),
              const SizedBox(height: 12),
              NovoMoneyField(controller: amountController, label: 'Valor'),
              const SizedBox(height: 12),
              NovoTextField(controller: noteController, label: 'Observação'),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Salvar acerto'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final amount = NovoMoneyField.parse(amountController);
    if (amount <= 0) {
      novoSnack(context, 'Informe um valor maior que zero.');
      return;
    }
    final now = DateTime.now();
    await ref
        .read(novoDataProvider.notifier)
        .addSettlement(
          NovoSettlement(
            id: const Uuid().v4(),
            month: monthKeyOf(_month),
            fromPerson: fromPerson,
            toPerson: fromPerson == 'partner' ? 'me' : 'partner',
            amount: amount,
            date: now,
            note: noteController.text.trim(),
            createdAt: now,
            updatedAt: now,
          ),
        );
    if (context.mounted) novoSnack(context, 'Acerto registrado.');
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.subtitle,
    required this.paid,
    required this.share,
    required this.color,
  });

  final String name;
  final String subtitle;
  final double paid;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: color,
                child: Text(
                  name.isEmpty ? '?' : name.substring(0, 1).toUpperCase(),
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              const SizedBox(height: 8),
              Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.kuanto.colors.textSecondary),
              ),
              const SizedBox(height: 8),
              Text('Pagou ${money(paid)}'),
              Text('Parte dele(a): ${money(share)}'),
            ],
          ),
        ),
      ),
    );
  }
}

/// Orcamento da casa do mes: plano de escopo casal, independente do escopo
/// selecionado na tela de planejamento.
final houseBudgetProvider =
    FutureProvider.family<({BudgetPlan plan, double spent}), DateTime>((
      ref,
      month,
    ) async {
      final repository = ref.watch(planningRepositoryProvider);
      final plan = await repository.getOrCreatePlanForMonth(
        month,
        scope: BudgetScope.couple,
      );
      final byCategory = await repository.getSpentByCategory(
        plan.month,
        scope: BudgetScope.couple,
      );
      final spent = byCategory.values.fold<double>(0, (sum, v) => sum + v);
      return (plan: plan, spent: spent);
    });

class _HouseBudgetCard extends ConsumerWidget {
  const _HouseBudgetCard({required this.month});

  final DateTime month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(houseBudgetProvider(month)).valueOrNull;
    final plan = data?.plan;
    final spent = data?.spent ?? 0;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: plan == null || plan.monthlyBudget <= 0
            ? const Text(
                'Sem orçamento da casa definido. Toque em "Planejar casal" '
                'para montar com as categorias da casa.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${money(spent)} de ${money(plan.monthlyBudget)}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: (spent / plan.monthlyBudget).clamp(0.0, 1.0),
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ],
              ),
      ),
    );
  }
}
