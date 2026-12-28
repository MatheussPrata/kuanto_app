import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/features/categories/provider/categories_provider.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

/// Relatórios do Kuanto: receita x despesa (6 meses), gasto por
/// categoria do mês e maiores gastos. O relatório completo antigo continua
/// acessível no fim da tela.
class ReportsNovoPage extends ConsumerWidget {
  const ReportsNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.kuanto.colors;
    final statsAsync = ref.watch(recentMonthlyStatsProvider);
    final transactions =
        ref.watch(transactionsListProvider).valueOrNull ??
        const <Transaction>[];
    final categories =
        ref.watch(categoriesListProvider).valueOrNull ?? const [];
    final categoryById = {for (final cat in categories) cat.id: cat};
    final now = DateTime.now();
    final monthTx = transactions.where(
      (tx) =>
          tx.isPaid && tx.date.year == now.year && tx.date.month == now.month,
    );
    final expenses = monthTx.where((tx) => tx.isExpense).toList();

    final byCategory = <String, double>{};
    for (final tx in expenses) {
      final key = tx.categoryId ?? 'sem-categoria';
      byCategory[key] = (byCategory[key] ?? 0) + tx.amount;
    }
    final categoryRows = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalExpense = expenses.fold<double>(0, (sum, tx) => sum + tx.amount);
    final biggest = [...expenses]..sort((a, b) => b.amount.compareTo(a.amount));

    return Scaffold(
      appBar: AppBar(title: const Text('Relatórios')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const NovoSectionTitle('Receita x despesa — últimos 6 meses'),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: statsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text('Erro ao carregar: $e'),
                data: (stats) {
                  if (stats.isEmpty ||
                      stats.every((s) => s.income == 0 && s.expense == 0)) {
                    return const Text(
                      'Sem movimentação nos últimos 6 meses ainda.',
                    );
                  }
                  final maxValue = stats.fold<double>(
                    0,
                    (m, s) => [
                      m,
                      s.income,
                      s.expense,
                    ].reduce((a, b) => a > b ? a : b),
                  );
                  return Column(
                    children: [
                      Row(
                        children: [
                          _Legend(color: c.income, label: 'Receita'),
                          const SizedBox(width: 16),
                          _Legend(color: c.expense, label: 'Despesa'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 170,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final s in stats)
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        _Bar(
                                          value: s.income,
                                          max: maxValue,
                                          color: c.income,
                                        ),
                                        const SizedBox(width: 4),
                                        _Bar(
                                          value: s.expense,
                                          max: maxValue,
                                          color: c.expense,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _monthShort(s.month),
                                      style: TextStyle(
                                        color: c.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Divider(height: 24),
                      for (final s in stats.reversed)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Expanded(child: Text(_monthLong(s.month))),
                              Text(
                                money(s.income),
                                style: TextStyle(color: c.income),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                money(s.expense),
                                style: TextStyle(color: c.expense),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                signedMoney(s.balance),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          const NovoSectionTitle('Gastos por categoria — este mês'),
          if (categoryRows.isEmpty)
            const NovoEmpty(
              icon: Icons.pie_chart_outline_rounded,
              title: 'Nenhuma despesa paga neste mês',
              subtitle: 'Lance e pague uma despesa para ver a divisão '
                  'por categoria.',
            )
          else
            for (final row in categoryRows)
              ListTile(
                title: Text(categoryById[row.key]?.name ?? 'Sem categoria'),
                subtitle: LinearProgressIndicator(
                  value: totalExpense <= 0
                      ? 0
                      : (row.value / totalExpense).clamp(0.0, 1.0),
                  color: categoryById[row.key] == null
                      ? c.brandPrimary
                      : Color(categoryById[row.key]!.color),
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(7),
                ),
                trailing: Text(
                  '${money(row.value)}\n'
                  '${totalExpense <= 0 ? 0 : (row.value / totalExpense * 100).toStringAsFixed(0)}%',
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          const NovoSectionTitle('Maiores gastos do mês'),
          if (biggest.isEmpty)
            const NovoEmpty(
              icon: Icons.receipt_long_outlined,
              title: 'Nenhum gasto neste mês',
              subtitle: 'Os maiores gastos do mês aparecem aqui.',
            )
          else
            for (final tx in biggest.take(5))
              ListTile(
                title: Text(tx.description),
                subtitle: Text(
                  '${tx.date.day.toString().padLeft(2, '0')}/'
                  '${tx.date.month.toString().padLeft(2, '0')}'
                  '${categoryById[tx.categoryId] != null ? ' • ${categoryById[tx.categoryId]!.name}' : ''}',
                ),
                trailing: Text(
                  money(tx.amount),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: c.expense,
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

  String _monthShort(String key) {
    final parts = key.split('-');
    if (parts.length != 2) return key;
    final month = int.tryParse(parts[1]) ?? 1;
    return monthNamesPt[month - 1].substring(0, 3);
  }

  String _monthLong(String key) {
    final parts = key.split('-');
    if (parts.length != 2) return key;
    final month = int.tryParse(parts[1]) ?? 1;
    return '${monthNamesPt[month - 1]} de ${parts[0]}';
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.value, required this.max, required this.color});

  final double value;
  final double max;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final height = max <= 0 ? 2.0 : (value / max * 130).clamp(2.0, 130.0);
    return Container(
      width: 14,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label),
      ],
    );
  }
}
