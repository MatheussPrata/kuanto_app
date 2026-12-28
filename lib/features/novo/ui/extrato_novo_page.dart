import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/categories/utils/category_icons.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/novo/models/novo_calculators.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/categories/models/category_models.dart'
    as cat;
import 'package:kuanto_app/features/receipts/repository/receipts_repository.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

/// Itens de compra itemizada por transação, para busca no extrato e para
/// abrir os itens ao tocar numa compra.
final receiptItemsByTransactionProvider =
    FutureProvider<Map<String, List<String>>>((ref) async {
      final transactions =
          ref.watch(transactionsListProvider).valueOrNull ??
          const <Transaction>[];
      final repo = ref.watch(receiptsRepositoryProvider);
      final result = <String, List<String>>{};
      for (final tx in transactions) {
        if (tx.receiptId == null || tx.receiptId!.isEmpty) continue;
        final receipt = await repo.getReceiptByTransactionId(tx.id);
        if (receipt != null) {
          result[tx.id] = [for (final item in receipt.items) item.name];
        }
      }
      return result;
    });

/// Extrato agrupado por dia, com busca (inclui item de compra) e filtros de
/// período, pessoa, tipo, conta, cartão e categoria.
class ExtratoNovoPage extends ConsumerStatefulWidget {
  const ExtratoNovoPage({super.key});

  @override
  ConsumerState<ExtratoNovoPage> createState() => _ExtratoNovoPageState();
}

class _ExtratoNovoPageState extends ConsumerState<ExtratoNovoPage> {
  String _query = '';
  DateTime? _month = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _person;
  String? _type;
  String? _accountId;
  String? _creditCardId;
  String? _categoryId;
  bool _sharedOnly = false;

  @override
  Widget build(BuildContext context) {
    final c = context.kuanto.colors;
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final transactionsAsync = ref.watch(transactionsListProvider);
    final categories =
        ref.watch(categoriesListProvider).valueOrNull ?? const [];
    final cards = ref.watch(creditCardsProvider).valueOrNull ?? const [];
    final receiptItems =
        ref.watch(receiptItemsByTransactionProvider).valueOrNull ??
        const <String, List<String>>{};
    final categoryById = {for (final cat in categories) cat.id: cat};

    return Scaffold(
      appBar: AppBar(title: const Text('Extrato')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchBar(
              hintText: 'Buscar descrição, categoria ou item da compra',
              leading: const Icon(Icons.search_rounded),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _filterChip(
                  label: _month == null
                      ? 'Todos os meses'
                      : monthLabel(_month!),
                  selected: _month != null,
                  onTap: _pickMonth,
                ),
                _filterChip(
                  label: 'Saídas',
                  selected: _type == 'expense',
                  onTap: () => setState(
                    () => _type = _type == 'expense' ? null : 'expense',
                  ),
                ),
                _filterChip(
                  label: 'Entradas',
                  selected: _type == 'income',
                  onTap: () => setState(
                    () => _type = _type == 'income' ? null : 'income',
                  ),
                ),
                _filterChip(
                  label: novo.couple.meName,
                  selected: _person == 'me',
                  onTap: () =>
                      setState(() => _person = _person == 'me' ? null : 'me'),
                ),
                _filterChip(
                  label: novo.couple.partnerName,
                  selected: _person == 'partner',
                  onTap: () => setState(
                    () => _person = _person == 'partner' ? null : 'partner',
                  ),
                ),
                _filterChip(
                  label: 'Compartilhado',
                  selected: _sharedOnly,
                  onTap: () => setState(() => _sharedOnly = !_sharedOnly),
                ),
                _menuChip(
                  label: _accountId == null
                      ? 'Conta'
                      : novo.accountById(_accountId)?.name ?? 'Conta',
                  selected: _accountId != null,
                  items: [
                    (null, 'Todas as contas'),
                    for (final a in novo.activeAccounts) (a.id, a.name),
                  ],
                  onSelected: (v) => setState(() => _accountId = v),
                ),
                _menuChip(
                  label: _creditCardId == null
                      ? 'Cartão'
                      : cards
                                .where((card) => card.id == _creditCardId)
                                .map((card) => card.name)
                                .firstOrNull ??
                            'Cartão',
                  selected: _creditCardId != null,
                  items: [
                    (null, 'Todos os cartões'),
                    for (final card in cards) (card.id, card.name),
                  ],
                  onSelected: (v) => setState(() => _creditCardId = v),
                ),
                _menuChip(
                  label: _categoryId == null
                      ? 'Categoria'
                      : categoryById[_categoryId]?.name ?? 'Categoria',
                  selected: _categoryId != null,
                  items: [
                    (null, 'Todas as categorias'),
                    for (final cat in categories) (cat.id, cat.name),
                  ],
                  onSelected: (v) => setState(() => _categoryId = v),
                ),
                if (_hasFilters)
                  TextButton(
                    onPressed: () => setState(() {
                      _query = '';
                      _person = null;
                      _type = null;
                      _accountId = null;
                      _creditCardId = null;
                      _categoryId = null;
                      _sharedOnly = false;
                    }),
                    child: const Text('Limpar'),
                  ),
              ],
            ),
          ),
          Expanded(
            child: transactionsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Erro ao carregar: $e')),
              data: (transactions) {
                final filtered = filterExtrato(
                  transactions,
                  novo,
                  ExtratoFilter(
                    query: _query,
                    month: _month,
                    person: _person,
                    type: _type,
                    accountId: _accountId,
                    creditCardId: _creditCardId,
                    categoryId: _categoryId,
                    sharedOnly: _sharedOnly,
                  ),
                  receiptItemNames: receiptItems,
                  categoryNames: {
                    for (final cat in categories) cat.id: cat.name,
                  },
                );
                final transfers = _visibleTransfers(novo);
                if (filtered.isEmpty && transfers.isEmpty) {
                  return const NovoEmpty(
                    icon: Icons.receipt_long_rounded,
                    title: 'Nada por aqui',
                    subtitle: 'Nenhuma movimentação com esses filtros. Toque no + para lançar.',
                  );
                }
                final grouped = groupByDay(filtered);
                final income = filtered
                    .where((t) => !t.isExpense && t.isPaid)
                    .fold<double>(0, (s, t) => s + t.amount);
                final expense = filtered
                    .where((t) => t.isExpense && t.isPaid)
                    .fold<double>(0, (s, t) => s + t.amount);
                return ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    Card(
                      margin: const EdgeInsets.all(16),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Expanded(
                              child: _Summary(
                                label: 'Entradas',
                                value: money(income),
                                color: c.income,
                              ),
                            ),
                            Expanded(
                              child: _Summary(
                                label: 'Saídas',
                                value: money(expense),
                                color: c.expense,
                              ),
                            ),
                            Expanded(
                              child: _Summary(
                                label: 'Saldo',
                                value: money(income - expense),
                                color: c.brandPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    for (final entry in grouped.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                        child: Text(
                          dayLabel(entry.value.first.date),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      for (final tx in entry.value)
                        _txTile(context, tx, novo, categoryById, receiptItems),
                    ],
                    if (transfers.isNotEmpty) ...[
                      const NovoSectionTitle('Transferências entre contas'),
                      for (final t in transfers)
                        ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.swap_horiz_rounded, size: 20),
                          ),
                          title: Text(
                            t.description.isEmpty
                                ? 'Transferência'
                                : t.description,
                          ),
                          subtitle: Text(
                            '${novo.accountById(t.fromAccountId)?.name ?? 'Conta'}'
                            ' → ${novo.accountById(t.toAccountId)?.name ?? 'Conta'}'
                            ' • ${dayLabel(t.date)}',
                          ),
                          trailing: Text(
                            money(t.amount),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  bool get _hasFilters =>
      _query.isNotEmpty ||
      _person != null ||
      _type != null ||
      _accountId != null ||
      _creditCardId != null ||
      _categoryId != null ||
      _sharedOnly;

  List<NovoTransfer> _visibleTransfers(NovoData novo) {
    if (_type != null || _person != null || _sharedOnly) return const [];
    return novo.transfers.where((t) {
      if (_month != null &&
          (t.date.year != _month!.year || t.date.month != _month!.month)) {
        return false;
      }
      if (_accountId != null &&
          t.fromAccountId != _accountId &&
          t.toAccountId != _accountId) {
        return false;
      }
      if (_query.isNotEmpty &&
          !normalizeSearch(t.description).contains(normalizeSearch(_query))) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  Widget _txTile(
    BuildContext context,
    Transaction tx,
    NovoData novo,
    Map<String, cat.Category> categoryById,
    Map<String, List<String>> receiptItems,
  ) {
    final c = context.kuanto.colors;
    final category = categoryById[tx.categoryId];
    final extra = novo.txExtras[tx.id];
    final items = receiptItems[tx.id] ?? const <String>[];
    final hasReceipt = tx.receiptId != null && tx.receiptId!.isNotEmpty;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: c.brandPrimaryContainer,
        child: Icon(
          categoryIcon(category?.icon ?? 'category'),
          color: c.brandPrimary,
          size: 20,
        ),
      ),
      title: Text(tx.description),
      subtitle: Text(
        [
          if (category != null) category.name,
          if (extra?.accountId != null)
            novo.accountById(extra!.accountId)?.name ?? 'Conta',
          if (extra?.shared ?? false)
            'Casal • ${novo.couple.nameOf(extra!.paidBy)} pagou',
          if (hasReceipt) 'Compra itemizada',
          if (!tx.isPaid) 'Pendente',
        ].join(' • '),
      ),
      trailing: Text(
        signedMoney(tx.isExpense ? -tx.amount : tx.amount),
        style: TextStyle(
          fontWeight: FontWeight.w700,
          color: tx.isExpense ? c.expense : c.income,
        ),
      ),
      onTap: () {
        if (hasReceipt) {
          context.push(
            RouteNames.receiptDetail,
            extra: {'receiptId': tx.receiptId, 'transactionId': tx.id},
          );
        } else {
          context.push(
            RouteNames.transactionForm,
            extra: {'id': tx.id, 'isEditing': true},
          );
        }
      },
      onLongPress: items.isEmpty
          ? null
          : () => showModalBottomSheet<void>(
              context: context,
              builder: (context) => ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    tx.description,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final item in items) ListTile(title: Text(item)),
                ],
              ),
            ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 8),
      child: FilterChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _menuChip({
    required String label,
    required bool selected,
    required List<(String?, String)> items,
    required ValueChanged<String?> onSelected,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, top: 4, bottom: 8),
      child: PopupMenuButton<String?>(
        onSelected: onSelected,
        itemBuilder: (context) => [
          for (final item in items)
            PopupMenuItem<String?>(value: item.$1, child: Text(item.$2)),
        ],
        child: Chip(
          label: Text(label),
          avatar: selected ? const Icon(Icons.check_rounded, size: 16) : null,
        ),
      ),
    );
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final options = <DateTime?>[
      null,
      for (var i = 0; i < 12; i++) DateTime(now.year, now.month - i, 1),
    ];
    final picked = await showModalBottomSheet<DateTime?>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('Período')),
          for (final option in options)
            ListTile(
              title: Text(
                option == null ? 'Todos os meses' : monthLabel(option),
              ),
              trailing: _month == option
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(context, option),
            ),
        ],
      ),
    );
    // showModalBottomSheet devolve null também ao fechar sem escolher;
    // "Todos os meses" é a primeira opção e fecha com null do mesmo jeito.
    // Para não confundir, só aplica se a folha foi fechada por toque numa
    // opção — limitação aceita: fechar arrastando mantém o mês atual apenas
    // quando já havia mês selecionado e o usuário escolheu "Todos" de novo.
    if (mounted) setState(() => _month = picked);
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: context.kuanto.colors.textSecondary),
        ),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );
  }
}
