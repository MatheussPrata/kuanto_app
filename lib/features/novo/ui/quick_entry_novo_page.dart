import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/categories/utils/category_icons.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/imports/services/category_suggestion_service.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/recurring/models/recurring_models.dart';
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/recurring/utils/recurring_dates.dart';
import 'package:kuanto_app/features/tags/provider/tags_provider.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    hide RecurringTransaction;
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

/// Lançamento rápido e completo do Kuanto Novo.
///
/// Despesa/receita gravam na tabela `transactions` existente (sync real,
/// aparece no app antigo) + extra da camada nova (conta/quem pagou/divisão).
/// Transferência fica na camada nova e não vira receita/despesa.
class QuickEntryNovoPage extends ConsumerStatefulWidget {
  const QuickEntryNovoPage({super.key, this.initialType = 'expense'});

  /// expense | income | transfer
  final String initialType;

  @override
  ConsumerState<QuickEntryNovoPage> createState() => _QuickEntryNovoPageState();
}

class _QuickEntryNovoPageState extends ConsumerState<QuickEntryNovoPage> {
  late String _type = widget.initialType;
  String _digits = '';
  final _description = TextEditingController();
  final _notes = TextEditingController();
  String? _categoryId;
  bool _categoryTouched = false;
  String? _accountId;
  String? _fromAccountId;
  String? _toAccountId;
  String? _creditCardId;
  String? _tagId;
  DateTime _date = DateTime.now();
  String _paidBy = 'me';
  bool _shared = false;
  double _splitPercentMe = 50;
  bool _installment = false;
  int _installments = 2;
  bool _recurring = false;
  bool _paid = true;
  bool _saving = false;
  bool _defaultsApplied = false;

  double get _amount => _digits.isEmpty ? 0 : int.parse(_digits) / 100;

  @override
  void dispose() {
    _description.dispose();
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kuanto.colors;
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final categories =
        ref.watch(categoriesListProvider).valueOrNull ?? const [];
    final cards = ref.watch(creditCardsProvider).valueOrNull ?? const [];
    final tags = ref.watch(tagsProvider).valueOrNull ?? const [];
    final history =
        ref.watch(transactionsListProvider).valueOrNull ??
        const <Transaction>[];

    if (!_defaultsApplied && novo.activeAccounts.isNotEmpty) {
      _defaultsApplied = true;
      _accountId = novo.activeAccounts.first.id;
      _fromAccountId = novo.activeAccounts.first.id;
      if (novo.activeAccounts.length > 1) {
        _toAccountId = novo.activeAccounts[1].id;
      }
      _splitPercentMe = novo.couple.defaultSplitPercentMe;
    }

    final isExpense = _type == 'expense';
    final visibleCategories = categories
        .where(
          (cat) => _type == 'transfer' || cat.isExpenseDefault == isExpense,
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Novo lançamento')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'expense',
                icon: Icon(Icons.arrow_upward_rounded),
                label: Text('Despesa'),
              ),
              ButtonSegment(
                value: 'income',
                icon: Icon(Icons.arrow_downward_rounded),
                label: Text('Receita'),
              ),
              ButtonSegment(
                value: 'transfer',
                icon: Icon(Icons.swap_horiz_rounded),
                label: Text('Transferir'),
              ),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() {
              _type = s.first;
              _categoryId = null;
              _categoryTouched = false;
            }),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              money(_amount),
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: _type == 'income'
                    ? c.income
                    : _type == 'expense'
                    ? c.expense
                    : c.brandPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          _NumericKeypad(
            onDigit: (d) => setState(() {
              if (_digits.length < 12) _digits += d;
            }),
            onBackspace: () => setState(() {
              if (_digits.isNotEmpty) {
                _digits = _digits.substring(0, _digits.length - 1);
              }
            }),
            onClear: () => setState(() => _digits = ''),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _description,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: _type == 'transfer'
                  ? 'Descrição (opcional)'
                  : 'Descrição',
              hintText: _type == 'expense'
                  ? 'Ex.: mercado, aluguel, farmácia'
                  : _type == 'income'
                  ? 'Ex.: salário, venda, reembolso'
                  : 'Ex.: guardar na poupança',
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) {
              if (_type == 'transfer' || _categoryTouched) return;
              final suggested = CategorySuggestionService.suggestCategory(
                description: value,
                isExpense: isExpense,
                history: history,
                availableCategories: categories,
              );
              if (suggested != null && suggested != _categoryId) {
                setState(() => _categoryId = suggested);
              }
            },
          ),
          if (_type != 'transfer') ...[
            const SizedBox(height: 16),
            Text('Categoria', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            if (visibleCategories.isEmpty)
              const Text('Nenhuma categoria cadastrada ainda.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cat in visibleCategories)
                    ChoiceChip(
                      avatar: Icon(categoryIcon(cat.icon), size: 18),
                      label: Text(cat.name),
                      selected: _categoryId == cat.id,
                      onSelected: (_) => setState(() {
                        _categoryId = cat.id;
                        _categoryTouched = true;
                      }),
                    ),
                ],
              ),
            const SizedBox(height: 16),
            AccountSelector(
              accounts: novo.activeAccounts,
              value: _accountId,
              onChanged: (v) => setState(() => _accountId = v),
            ),
            if (isExpense && cards.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                value: cards.any((card) => card.id == _creditCardId)
                    ? _creditCardId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Cartão de crédito (opcional)',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Sem cartão'),
                  ),
                  for (final card in cards)
                    DropdownMenuItem<String?>(
                      value: card.id,
                      child: Text(card.name),
                    ),
                ],
                onChanged: (v) => setState(() => _creditCardId = v),
              ),
            ],
          ] else ...[
            const SizedBox(height: 16),
            if (novo.activeAccounts.length < 2)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Cadastre pelo menos duas contas em Mais > Contas '
                    'para transferir entre elas.',
                  ),
                ),
              )
            else ...[
              AccountSelector(
                accounts: novo.activeAccounts,
                value: _fromAccountId,
                label: 'Sai da conta',
                onChanged: (v) => setState(() => _fromAccountId = v),
              ),
              const SizedBox(height: 12),
              AccountSelector(
                accounts: novo.activeAccounts,
                value: _toAccountId,
                label: 'Entra na conta',
                onChanged: (v) => setState(() => _toAccountId = v),
              ),
            ],
          ],
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today_rounded),
            title: const Text('Data'),
            subtitle: Text(dayLabel(_date)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: _pickDate,
          ),
          if (_type != 'transfer') ...[
            PersonSelector(
              couple: novo.couple,
              value: _paidBy,
              label: isExpense ? 'Quem pagou' : 'Quem recebeu',
              onChanged: (v) => setState(() => _paidBy = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Compartilhado com o casal'),
              subtitle: const Text('Entra no acerto do mês'),
              value: _shared,
              onChanged: (v) => setState(() => _shared = v),
            ),
            if (_shared) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Divisão: ${novo.couple.meName} '
                      '${_splitPercentMe.toStringAsFixed(0)}% • '
                      '${novo.couple.partnerName} '
                      '${(100 - _splitPercentMe).toStringAsFixed(0)}%',
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _splitPercentMe = 50),
                    child: const Text('50/50'),
                  ),
                ],
              ),
              Slider(
                value: _splitPercentMe,
                min: 0,
                max: 100,
                divisions: 20,
                label: '${_splitPercentMe.toStringAsFixed(0)}%',
                onChanged: (v) => setState(() => _splitPercentMe = v),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(isExpense ? 'Já paguei' : 'Já recebi'),
              value: _paid,
              onChanged: (v) => setState(() => _paid = v),
            ),
            if (isExpense) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Parcelado'),
                subtitle: _installment
                    ? Text(
                        '$_installments x de ${money(_amount / _installments)}',
                      )
                    : null,
                value: _installment,
                onChanged: (v) => setState(() => _installment = v),
              ),
              if (_installment)
                Row(
                  children: [
                    const Text('Parcelas'),
                    const Spacer(),
                    IconButton(
                      onPressed: _installments > 2
                          ? () => setState(() => _installments--)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline_rounded),
                    ),
                    Text(
                      '$_installments',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    IconButton(
                      onPressed: _installments < 60
                          ? () => setState(() => _installments++)
                          : null,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Repetir todo mês'),
              subtitle: const Text('Vira conta fixa recorrente'),
              value: _recurring,
              onChanged: (v) => setState(() => _recurring = v),
            ),
            if (tags.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                value: tags.any((t) => t.id == _tagId) ? _tagId : null,
                decoration: const InputDecoration(
                  labelText: 'Tag (opcional)',
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Sem tag'),
                  ),
                  for (final tag in tags)
                    DropdownMenuItem<String?>(
                      value: tag.id,
                      child: Text(tag.name),
                    ),
                ],
                onChanged: (v) => setState(() => _tagId = v),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _notes,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Observação (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(
              _type == 'transfer'
                  ? 'Transferir'
                  : _type == 'income'
                  ? 'Lançar receita'
                  : 'Lançar despesa',
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (_amount <= 0) {
      novoSnack(context, 'Informe um valor maior que zero.');
      return;
    }
    setState(() => _saving = true);
    try {
      if (_type == 'transfer') {
        if (_fromAccountId == null ||
            _toAccountId == null ||
            _fromAccountId == _toAccountId) {
          novoSnack(context, 'Escolha duas contas diferentes.');
          return;
        }
        final now = DateTime.now();
        await ref
            .read(novoDataProvider.notifier)
            .addTransfer(
              NovoTransfer(
                id: const Uuid().v4(),
                fromAccountId: _fromAccountId!,
                toAccountId: _toAccountId!,
                amount: _amount,
                date: _date,
                description: _description.text.trim(),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else {
        final description = _description.text.trim();
        if (description.isEmpty) {
          novoSnack(context, 'Escreva uma descrição.');
          return;
        }
        final now = DateTime.now();
        final userId = ref.read(currentUserProvider)?.id ?? 'guest';
        final isExpense = _type == 'expense';
        final transaction = Transaction(
          id: const Uuid().v4(),
          userId: userId,
          amount: _amount,
          description: description,
          date: _date,
          categoryId: _categoryId,
          tagId: _tagId,
          creditCardId: isExpense ? _creditCardId : null,
          paymentMethod: _creditCardId != null && isExpense
              ? PaymentMethods.creditCard
              : PaymentMethods.pix,
          isExpense: isExpense,
          isInstallment: isExpense && _installment,
          installmentNumber: 1,
          totalInstallments: isExpense && _installment ? _installments : 1,
          isPaid: _paid,
          notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
          createdAt: now,
          updatedAt: now,
        );
        final created = await ref
            .read(transactionsRepositoryProvider)
            .createTransaction(transaction);
        for (final tx in created) {
          await ref
              .read(novoDataProvider.notifier)
              .setTxExtra(
                TxExtra(
                  transactionId: tx.id,
                  accountId: _accountId,
                  paidBy: _paidBy,
                  shared: _shared,
                  splitPercentMe: _splitPercentMe,
                  updatedAt: DateTime.now(),
                ),
              );
        }
        if (_recurring) {
          await ref
              .read(recurringRepositoryProvider)
              .createRecurring(
                RecurringTransaction(
                  id: const Uuid().v4(),
                  userId: userId,
                  description: description,
                  amount: _amount,
                  type: isExpense ? 'expense' : 'income',
                  categoryId: _categoryId,
                  creditCardId: isExpense ? _creditCardId : null,
                  frequency: 'monthly',
                  dayOfMonth: _date.day,
                  startDate: _date,
                  isActive: true,
                  nextDueDate: RecurringDates.nextDue(
                    _date,
                    'monthly',
                    preferredDay: _date.day,
                  ),
                  createdAt: now,
                ),
              );
          ref.invalidate(recurringListProvider);
        }
        invalidateTransactionMutation(ref);
      }
      if (mounted) {
        novoSnack(context, 'Lançamento salvo.');
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) novoSnack(context, 'Erro ao salvar: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _NumericKeypad extends StatelessWidget {
  const _NumericKeypad({
    required this.onDigit,
    required this.onBackspace,
    required this.onClear,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    Widget key(String label, VoidCallback onTap, {IconData? icon}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: icon != null
                ? Icon(icon)
                : Text(
                    label,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      );
    }

    return Column(
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(children: [for (final d in row) key(d, () => onDigit(d))]),
        Row(
          children: [
            key('C', onClear),
            key('0', () => onDigit('0')),
            key('', onBackspace, icon: Icons.backspace_outlined),
          ],
        ),
      ],
    );
  }
}
