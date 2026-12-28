import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/novo/models/novo_calculators.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/vaults/provider/vaults_provider.dart';

// ------------------------------------------------------------------ Contas

class AccountsNovoPage extends ConsumerWidget {
  const AccountsNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final transactions =
        ref.watch(transactionsListProvider).valueOrNull ??
        const <Transaction>[];
    final total = totalAccountsBalance(transactions, novo);
    return Scaffold(
      appBar: AppBar(title: const Text('Contas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editAccount(context, ref, novo, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova conta'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Saldo total nas contas'),
                  Text(
                    money(total),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: novo.activeAccounts.length < 2
                        ? null
                        : () => _transfer(context, ref, novo),
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: const Text('Transferir entre contas'),
                  ),
                  if (novo.activeAccounts.length < 2)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Cadastre duas contas para poder transferir.',
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (novo.activeAccounts.isEmpty)
            NovoEmpty(
              icon: Icons.account_balance_rounded,
              title: 'Nenhuma conta cadastrada',
              subtitle: 'Cadastre banco, poupança ou dinheiro para acompanhar o saldo de cada um.',
              actionLabel: 'Cadastrar conta',
              onAction: () => _editAccount(context, ref, novo, null),
            )
          else
            for (final account in novo.activeAccounts)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(account.color),
                  child: Icon(
                    accountIcon(account.type),
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                title: Text(account.name),
                subtitle: Text(
                  '${account.typeLabel} • '
                  '${account.owner == 'shared' ? 'do casal' : novo.couple.nameOf(account.owner)}',
                ),
                trailing: Text(
                  money(accountBalance(account, transactions, novo)),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                onTap: () => _editAccount(context, ref, novo, account),
              ),
          if (novo.transfers.isNotEmpty) ...[
            const NovoSectionTitle('Transferências recentes'),
            for (final t in ([
              ...novo.transfers,
            ]..sort((a, b) => b.date.compareTo(a.date))).take(10))
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded),
                title: Text(
                  t.description.isEmpty ? 'Transferência' : t.description,
                ),
                subtitle: Text(
                  '${novo.accountById(t.fromAccountId)?.name ?? 'Conta'} → '
                  '${novo.accountById(t.toAccountId)?.name ?? 'Conta'} • '
                  '${dayLabel(t.date)}',
                ),
                trailing: Text(money(t.amount)),
                onLongPress: () async {
                  final ok = await novoConfirm(
                    context,
                    title: 'Excluir transferência?',
                    message: 'Os saldos das duas contas voltam.',
                    confirmLabel: 'Excluir',
                  );
                  if (ok) {
                    await ref
                        .read(novoDataProvider.notifier)
                        .deleteTransfer(t.id);
                  }
                },
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _editAccount(
    BuildContext context,
    WidgetRef ref,
    NovoData novo,
    NovoAccount? existing,
  ) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final initial = TextEditingController(
      text: existing == null
          ? ''
          : NovoMoneyField.initial(existing.initialBalance),
    );
    var type = existing?.type ?? 'checking';
    var owner = existing?.owner ?? 'me';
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
              Text(
                existing == null ? 'Nova conta' : 'Editar conta',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              NovoTextField(controller: name, label: 'Nome da conta'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: type,
                decoration: const InputDecoration(
                  labelText: 'Tipo',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 'checking',
                    child: Text('Conta corrente'),
                  ),
                  DropdownMenuItem(value: 'savings', child: Text('Poupança')),
                  DropdownMenuItem(
                    value: 'wallet',
                    child: Text('Carteira / dinheiro'),
                  ),
                  DropdownMenuItem(value: 'other', child: Text('Outra')),
                ],
                onChanged: (v) => setSheetState(() => type = v ?? 'checking'),
              ),
              const SizedBox(height: 12),
              NovoMoneyField(
                controller: initial,
                label: 'Saldo inicial (hoje)',
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: owner,
                decoration: const InputDecoration(
                  labelText: 'De quem é',
                  border: OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem(
                    value: 'me',
                    child: Text(novo.couple.meName),
                  ),
                  DropdownMenuItem(
                    value: 'partner',
                    child: Text(novo.couple.partnerName),
                  ),
                  const DropdownMenuItem(
                    value: 'shared',
                    child: Text('Do casal'),
                  ),
                ],
                onChanged: (v) => setSheetState(() => owner = v ?? 'me'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Salvar conta'),
              ),
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(novoDataProvider.notifier)
                        .upsertAccount(existing.copyWith(isArchived: true));
                    if (context.mounted) Navigator.pop(context, false);
                  },
                  child: const Text('Arquivar conta'),
                ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    if (name.text.trim().isEmpty) {
      novoSnack(context, 'Dê um nome para a conta.');
      return;
    }
    final now = DateTime.now();
    await ref
        .read(novoDataProvider.notifier)
        .upsertAccount(
          existing?.copyWith(
                name: name.text.trim(),
                type: type,
                initialBalance: NovoMoneyField.parse(initial),
                owner: owner,
              ) ??
              NovoAccount(
                id: const Uuid().v4(),
                name: name.text.trim(),
                type: type,
                initialBalance: NovoMoneyField.parse(initial),
                owner: owner,
                createdAt: now,
                updatedAt: now,
              ),
        );
    if (context.mounted) novoSnack(context, 'Conta salva.');
  }

  Future<void> _transfer(
    BuildContext context,
    WidgetRef ref,
    NovoData novo,
  ) async {
    String? from = novo.activeAccounts.first.id;
    String? to = novo.activeAccounts[1].id;
    final amount = TextEditingController();
    final description = TextEditingController();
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
                'Transferir entre contas',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              AccountSelector(
                accounts: novo.activeAccounts,
                value: from,
                label: 'Sai da conta',
                onChanged: (v) => setSheetState(() => from = v),
              ),
              const SizedBox(height: 12),
              AccountSelector(
                accounts: novo.activeAccounts,
                value: to,
                label: 'Entra na conta',
                onChanged: (v) => setSheetState(() => to = v),
              ),
              const SizedBox(height: 12),
              NovoMoneyField(controller: amount, label: 'Valor'),
              const SizedBox(height: 12),
              NovoTextField(
                controller: description,
                label: 'Descrição (opcional)',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Transferir'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final value = NovoMoneyField.parse(amount);
    if (value <= 0 || from == null || to == null || from == to) {
      novoSnack(context, 'Confira o valor e escolha duas contas diferentes.');
      return;
    }
    final now = DateTime.now();
    await ref
        .read(novoDataProvider.notifier)
        .addTransfer(
          NovoTransfer(
            id: const Uuid().v4(),
            fromAccountId: from!,
            toAccountId: to!,
            amount: value,
            date: now,
            description: description.text.trim(),
            createdAt: now,
            updatedAt: now,
          ),
        );
    if (context.mounted) novoSnack(context, 'Transferência feita.');
  }
}

// ------------------------------------------------------------------ Dívidas

class DebtsNovoPage extends ConsumerWidget {
  const DebtsNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final commitment = debtCommitment(novo.activeDebts, DateTime.now());
    final totalRemaining = novo.activeDebts.fold<double>(
      0,
      (s, d) => s + d.remainingAmount,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Dívidas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editDebt(context, ref, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nova dívida'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Total que falta pagar'),
                  Text(
                    money(totalRemaining),
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Compromisso dos próximos 6 meses',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  for (final item in commitment)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Expanded(child: Text(monthLabel(item.month))),
                          Text(
                            money(item.total),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (novo.activeDebts.isEmpty)
            NovoEmpty(
              icon: Icons.credit_score_rounded,
              title: 'Nenhuma dívida cadastrada',
              subtitle: 'Financiamento, empréstimo ou parcelamento fora do cartão entram aqui.',
              actionLabel: 'Cadastrar dívida',
              onAction: () => _editDebt(context, ref, null),
            )
          else
            for (final debt in novo.activeDebts)
              Card(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              debt.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_rounded),
                            onPressed: () => _editDebt(context, ref, debt),
                          ),
                        ],
                      ),
                      if (debt.creditor.isNotEmpty) Text(debt.creditor),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: debt.totalInstallments <= 0
                            ? 0
                            : (debt.paidInstallments / debt.totalInstallments)
                                  .clamp(0.0, 1.0),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        debt.isSettled
                            ? 'Quitada 🎉'
                            : '${debt.paidInstallments}/${debt.totalInstallments} parcelas • '
                                  'faltam ${money(debt.remainingAmount)} • '
                                  'próxima ${money(debt.installmentAmount)} '
                                  'em ${dayLabel(debt.nextDueDate(DateTime.now()))}',
                      ),
                      if (!debt.isSettled) ...[
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () =>
                              _payInstallment(context, ref, novo, debt),
                          icon: const Icon(Icons.payments_rounded),
                          label: const Text('Pagar parcela'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _payInstallment(
    BuildContext context,
    WidgetRef ref,
    NovoData novo,
    NovoDebt debt,
  ) async {
    final amount = TextEditingController(
      text: NovoMoneyField.initial(debt.installmentAmount),
    );
    String? accountId = novo.activeAccounts.isEmpty
        ? null
        : novo.activeAccounts.first.id;
    var createExpense = true;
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
              Text(
                'Pagar parcela de ${debt.name}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              NovoMoneyField(controller: amount, label: 'Valor da parcela'),
              const SizedBox(height: 12),
              AccountSelector(
                accounts: novo.activeAccounts,
                value: accountId,
                label: 'Sai da conta',
                onChanged: (v) => setSheetState(() => accountId = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lançar como despesa no extrato'),
                value: createExpense,
                onChanged: (v) => setSheetState(() => createExpense = v),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirmar pagamento'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final value = NovoMoneyField.parse(amount);
    if (value <= 0) {
      novoSnack(context, 'Informe um valor maior que zero.');
      return;
    }
    String? transactionId;
    if (createExpense) {
      final categories =
          ref.read(categoriesListProvider).valueOrNull ?? const [];
      final contas = categories
          .where(
            (cat) =>
                cat.isExpenseDefault &&
                normalizeSearch(cat.name).contains('conta'),
          )
          .firstOrNull;
      final now = DateTime.now();
      final created = await ref
          .read(transactionsRepositoryProvider)
          .createTransaction(
            Transaction(
              id: const Uuid().v4(),
              userId: ref.read(currentUserProvider)?.id ?? 'guest',
              amount: value,
              description: 'Parcela: ${debt.name}',
              date: now,
              categoryId: contas?.id,
              paymentMethod: PaymentMethods.pix,
              isExpense: true,
              isPaid: true,
              createdAt: now,
              updatedAt: now,
            ),
          );
      transactionId = created.first.id;
      await ref
          .read(novoDataProvider.notifier)
          .setTxExtra(
            TxExtra(
              transactionId: transactionId,
              accountId: accountId,
              updatedAt: DateTime.now(),
            ),
          );
      invalidateTransactionMutation(ref);
    }
    await ref
        .read(novoDataProvider.notifier)
        .upsertDebt(
          debt.copyWith(
            paidInstallments: debt.paidInstallments + 1,
            payments: [
              ...debt.payments,
              NovoDebtPayment(
                amount: value,
                date: DateTime.now(),
                installmentNumber: debt.paidInstallments + 1,
                transactionId: transactionId,
              ),
            ],
          ),
        );
    if (context.mounted) novoSnack(context, 'Parcela paga.');
  }

  Future<void> _editDebt(
    BuildContext context,
    WidgetRef ref,
    NovoDebt? existing,
  ) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final creditor = TextEditingController(text: existing?.creditor ?? '');
    final total = TextEditingController(
      text: existing == null
          ? ''
          : NovoMoneyField.initial(existing.totalAmount),
    );
    final installment = TextEditingController(
      text: existing == null
          ? ''
          : NovoMoneyField.initial(existing.installmentAmount),
    );
    final totalInstallments = TextEditingController(
      text: '${existing?.totalInstallments ?? 12}',
    );
    final paidInstallments = TextEditingController(
      text: '${existing?.paidInstallments ?? 0}',
    );
    final dueDay = TextEditingController(text: '${existing?.dueDay ?? 10}');
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                existing == null ? 'Nova dívida' : 'Editar dívida',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              NovoTextField(
                controller: name,
                label: 'Nome (ex.: moto, empréstimo)',
              ),
              const SizedBox(height: 12),
              NovoTextField(
                controller: creditor,
                label: 'Para quem deve (opcional)',
              ),
              const SizedBox(height: 12),
              NovoMoneyField(controller: total, label: 'Valor total da dívida'),
              const SizedBox(height: 12),
              NovoMoneyField(
                controller: installment,
                label: 'Valor da parcela',
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NovoTextField(
                      controller: totalInstallments,
                      label: 'Total de parcelas',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NovoTextField(
                      controller: paidInstallments,
                      label: 'Já pagas',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: NovoTextField(
                      controller: dueDay,
                      label: 'Dia do vencimento',
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Salvar dívida'),
              ),
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(novoDataProvider.notifier)
                        .upsertDebt(existing.copyWith(isArchived: true));
                    if (context.mounted) Navigator.pop(context, false);
                  },
                  child: const Text('Arquivar dívida'),
                ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    if (name.text.trim().isEmpty) {
      novoSnack(context, 'Dê um nome para a dívida.');
      return;
    }
    final now = DateTime.now();
    await ref
        .read(novoDataProvider.notifier)
        .upsertDebt(
          existing?.copyWith(
                name: name.text.trim(),
                creditor: creditor.text.trim(),
                totalAmount: NovoMoneyField.parse(total),
                installmentAmount: NovoMoneyField.parse(installment),
                totalInstallments: int.tryParse(totalInstallments.text) ?? 1,
                paidInstallments: int.tryParse(paidInstallments.text) ?? 0,
                dueDay: (int.tryParse(dueDay.text) ?? 10).clamp(1, 31),
              ) ??
              NovoDebt(
                id: const Uuid().v4(),
                name: name.text.trim(),
                creditor: creditor.text.trim(),
                totalAmount: NovoMoneyField.parse(total),
                installmentAmount: NovoMoneyField.parse(installment),
                totalInstallments: int.tryParse(totalInstallments.text) ?? 1,
                paidInstallments: int.tryParse(paidInstallments.text) ?? 0,
                dueDay: (int.tryParse(dueDay.text) ?? 10).clamp(1, 31),
                createdAt: now,
                updatedAt: now,
              ),
        );
    if (context.mounted) novoSnack(context, 'Dívida salva.');
  }
}

// -------------------------------------------------------------- Patrimônio

class PatrimonioNovoPage extends ConsumerWidget {
  const PatrimonioNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.kuanto.colors;
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final transactions =
        ref.watch(transactionsListProvider).valueOrNull ??
        const <Transaction>[];
    final vaults = ref.watch(vaultsListProvider).valueOrNull ?? const [];
    final vaultsTotal = vaults
        .where((v) => !v.isArchived)
        .fold<double>(0, (s, v) => s + v.totalSaved);
    final p = patrimonio(transactions, novo, vaultsTotal: vaultsTotal);
    return Scaffold(
      appBar: AppBar(title: const Text('Patrimônio')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editInvestment(context, ref, null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Novo investimento'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Patrimônio líquido'),
                  Text(
                    money(p.net),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _PatrimonioRow(
                    label: 'Contas',
                    value: p.accounts,
                    color: c.brandPrimary,
                  ),
                  _PatrimonioRow(
                    label: 'Investimentos',
                    value: p.investments,
                    color: c.income,
                  ),
                  _PatrimonioRow(
                    label: 'Cofres',
                    value: p.vaults,
                    color: c.coupleAccent,
                  ),
                  _PatrimonioRow(
                    label: 'Dívidas',
                    value: -p.debts,
                    color: c.expense,
                  ),
                ],
              ),
            ),
          ),
          const NovoSectionTitle('Investimentos'),
          if (novo.activeInvestments.isEmpty)
            NovoEmpty(
              icon: Icons.trending_up_rounded,
              title: 'Nenhum investimento ainda',
              subtitle: 'CDB, Tesouro, FII, poupança… cadastre para acompanhar o patrimônio.',
              actionLabel: 'Cadastrar investimento',
              onAction: () => _editInvestment(context, ref, null),
            )
          else
            for (final investment in novo.activeInvestments)
              Card(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              investment.name,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Chip(label: Text(investment.type)),
                          IconButton(
                            icon: const Icon(Icons.edit_rounded),
                            onPressed: () =>
                                _editInvestment(context, ref, investment),
                          ),
                        ],
                      ),
                      Text(
                        money(investment.currentAmount),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _movement(
                                context,
                                ref,
                                novo,
                                investment,
                                isContribution: true,
                              ),
                              icon: const Icon(Icons.arrow_downward_rounded),
                              label: const Text('Aportar'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _movement(
                                context,
                                ref,
                                novo,
                                investment,
                                isContribution: false,
                              ),
                              icon: const Icon(Icons.arrow_upward_rounded),
                              label: const Text('Resgatar'),
                            ),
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

  Future<void> _movement(
    BuildContext context,
    WidgetRef ref,
    NovoData novo,
    NovoInvestment investment, {
    required bool isContribution,
  }) async {
    final amount = TextEditingController();
    String? accountId = novo.activeAccounts.isEmpty
        ? null
        : novo.activeAccounts.first.id;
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
              Text(
                isContribution
                    ? 'Aportar em ${investment.name}'
                    : 'Resgatar de ${investment.name}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              NovoMoneyField(controller: amount, label: 'Valor'),
              const SizedBox(height: 12),
              AccountSelector(
                accounts: novo.activeAccounts,
                value: accountId,
                label: isContribution ? 'Sai da conta' : 'Entra na conta',
                onChanged: (v) => setSheetState(() => accountId = v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(isContribution ? 'Aportar' : 'Resgatar'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    final value = NovoMoneyField.parse(amount);
    if (value <= 0) {
      novoSnack(context, 'Informe um valor maior que zero.');
      return;
    }
    if (!isContribution && value > investment.currentAmount) {
      novoSnack(context, 'Resgate maior que o saldo do investimento.');
      return;
    }
    final signed = isContribution ? value : -value;
    final now = DateTime.now();
    await ref
        .read(novoDataProvider.notifier)
        .addInvestmentMovement(
          NovoInvestmentMovement(
            id: const Uuid().v4(),
            investmentId: investment.id,
            accountId: accountId,
            amount: signed,
            date: now,
            description: isContribution ? 'Aporte' : 'Resgate',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await ref
        .read(novoDataProvider.notifier)
        .upsertInvestment(
          investment.copyWith(currentAmount: investment.currentAmount + signed),
        );
    if (context.mounted) {
      novoSnack(context, isContribution ? 'Aporte feito.' : 'Resgate feito.');
    }
  }

  Future<void> _editInvestment(
    BuildContext context,
    WidgetRef ref,
    NovoInvestment? existing,
  ) async {
    final name = TextEditingController(text: existing?.name ?? '');
    final current = TextEditingController(
      text: existing == null
          ? ''
          : NovoMoneyField.initial(existing.currentAmount),
    );
    var type = existing?.type ?? 'CDB';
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
              Text(
                existing == null ? 'Novo investimento' : 'Editar investimento',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              NovoTextField(controller: name, label: 'Nome'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: type,
                decoration: const InputDecoration(
                  labelText: 'Tipo',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'CDB', child: Text('CDB')),
                  DropdownMenuItem(value: 'Tesouro', child: Text('Tesouro')),
                  DropdownMenuItem(value: 'FII', child: Text('FII')),
                  DropdownMenuItem(value: 'Ações', child: Text('Ações')),
                  DropdownMenuItem(value: 'Poupança', child: Text('Poupança')),
                  DropdownMenuItem(value: 'Cripto', child: Text('Cripto')),
                  DropdownMenuItem(value: 'Outro', child: Text('Outro')),
                ],
                onChanged: (v) => setSheetState(() => type = v ?? 'CDB'),
              ),
              const SizedBox(height: 12),
              NovoMoneyField(
                controller: current,
                label: 'Saldo atual investido',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Salvar investimento'),
              ),
              if (existing != null)
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(novoDataProvider.notifier)
                        .upsertInvestment(existing.copyWith(isArchived: true));
                    if (context.mounted) Navigator.pop(context, false);
                  },
                  child: const Text('Arquivar investimento'),
                ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    if (name.text.trim().isEmpty) {
      novoSnack(context, 'Dê um nome para o investimento.');
      return;
    }
    final now = DateTime.now();
    await ref
        .read(novoDataProvider.notifier)
        .upsertInvestment(
          existing?.copyWith(
                name: name.text.trim(),
                type: type,
                currentAmount: NovoMoneyField.parse(current),
              ) ??
              NovoInvestment(
                id: const Uuid().v4(),
                name: name.text.trim(),
                type: type,
                currentAmount: NovoMoneyField.parse(current),
                createdAt: now,
                updatedAt: now,
              ),
        );
    if (context.mounted) novoSnack(context, 'Investimento salvo.');
  }
}

class _PatrimonioRow extends StatelessWidget {
  const _PatrimonioRow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text(
            money(value),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
