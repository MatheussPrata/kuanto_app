import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/core/theme/app_theme.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/novo/data/novo_repository.dart';
import 'package:kuanto_app/features/novo/models/novo_calculators.dart';
import 'package:kuanto_app/features/novo/models/novo_models.dart';
import 'package:kuanto_app/features/novo/ui/novo_common.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/settings/services/backup_service.dart';
import 'package:kuanto_app/features/sync/ui/pages/sync_pending_page.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';

/// Aba Mais: contas, cartões, contas fixas, orçamentos, relatórios,
/// dívidas, patrimônio, metas/cofres, configurações e funcionalidades.
class MaisNovoPage extends ConsumerWidget {
  const MaisNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final transactions =
        ref.watch(transactionsListProvider).valueOrNull ??
        const <Transaction>[];
    final user = ref.watch(currentUserProvider);
    final sync = ref.watch(syncStatusProvider);
    final accountsTotal = totalAccountsBalance(transactions, novo);
    final debtsTotal = novo.activeDebts.fold<double>(
      0,
      (s, d) => s + d.remainingAmount,
    );
    final investmentsTotal = novo.activeInvestments.fold<double>(
      0,
      (s, i) => s + i.currentAmount,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Mais')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ListTile(
            leading: NovoAvatar(
              name: user?.username ?? novo.couple.meName,
              color: context.kuanto.colors.coupleAccent,
            ),
            title: Text(user?.username ?? novo.couple.meName),
            subtitle: Text(user?.email ?? 'Conta do Kuanto'),
          ),
          ListTile(
            leading: Icon(
              sync.status == SyncConnectionState.offline
                  ? Icons.cloud_off_rounded
                  : Icons.cloud_done_rounded,
            ),
            title: const Text('Sincronização'),
            subtitle: Text(
              sync.message ??
                  (sync.lastSyncedAt == null
                      ? 'Offline-first: salva no aparelho e sincroniza quando der.'
                      : 'Última sincronização ${dayLabel(sync.lastSyncedAt!)}'),
            ),
            trailing: TextButton(
              onPressed: () async {
                try {
                  await runStartupSync(ref);
                  await ref.read(novoDataProvider.notifier).refresh();
                  if (context.mounted) {
                    novoSnack(context, 'Sincronizado.');
                  }
                } catch (_) {
                  if (context.mounted) {
                    novoSnack(
                      context,
                      'Sem conexão agora. Fica salvo no aparelho.',
                    );
                  }
                }
              },
              child: const Text('Sincronizar'),
            ),
          ),
          ListTile(
            leading: NovoIconBox(icon: Icons.sync_problem_outlined),
            title: const Text(
              'Pendências de sincronização',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text(
              'Último sync, conflitos e reenvio do que ficou pendente',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SyncPendingPage(),
              ),
            ),
          ),
          const Divider(),
          _item(
            context,
            icon: Icons.account_balance_rounded,
            title: 'Contas',
            subtitle: novo.activeAccounts.isEmpty
                ? 'Cadastre banco, poupança e dinheiro'
                : '${novo.activeAccounts.length} conta(s) • ${money(accountsTotal)}',
            route: RouteNames.novoAccounts,
          ),
          _item(
            context,
            icon: Icons.credit_card_rounded,
            title: 'Cartões',
            subtitle: 'Fatura, fechamento, vencimento, limite e parcelas',
            route: RouteNames.creditCards,
          ),
          _item(
            context,
            icon: Icons.event_repeat_rounded,
            title: 'Contas fixas e agenda',
            subtitle: 'Calendário de vencimentos, marcar pago e pausar',
            route: RouteNames.novoFixedBills,
          ),
          _item(
            context,
            icon: Icons.pie_chart_rounded,
            title: 'Orçamentos por categoria',
            subtitle: 'Quanto pode gastar em cada categoria do mês',
            route: RouteNames.novoBudgets,
            before: () => ref.read(selectedBudgetScopeProvider.notifier).state =
                BudgetScope.individual,
          ),
          _item(
            context,
            icon: Icons.bar_chart_rounded,
            title: 'Relatórios',
            subtitle: 'Receita x despesa, categorias e maiores gastos',
            route: RouteNames.novoReports,
          ),
          _item(
            context,
            icon: Icons.credit_score_rounded,
            title: 'Dívidas',
            subtitle: novo.activeDebts.isEmpty
                ? 'Financiamentos e empréstimos'
                : 'Faltam ${money(debtsTotal)} • compromisso de 6 meses',
            route: RouteNames.novoDebts,
          ),
          _item(
            context,
            icon: Icons.trending_up_rounded,
            title: 'Patrimônio e investimentos',
            subtitle: novo.activeInvestments.isEmpty
                ? 'Contas + investimentos + cofres − dívidas'
                : 'Investido: ${money(investmentsTotal)}',
            route: RouteNames.novoPatrimonio,
          ),
          _item(
            context,
            icon: Icons.flag_rounded,
            title: 'Metas',
            subtitle: 'Objetivos com valor alvo e prazo',
            route: RouteNames.goals,
          ),
          _item(
            context,
            icon: Icons.savings_rounded,
            title: 'Cofres',
            subtitle: 'Reserva e cofres do casal',
            route: RouteNames.vaults,
          ),
          const Divider(),
          _item(
            context,
            icon: Icons.settings_rounded,
            title: 'Configurações',
            subtitle: 'Categorias, perfil do casal, tema e exportar',
            route: RouteNames.novoSettings,
          ),
          _item(
            context,
            icon: Icons.apps_rounded,
            title: 'Funcionalidades',
            subtitle: 'Tudo que o Kuanto faz, num lugar só',
            route: RouteNames.novoFeatures,
          ),
          _item(
            context,
            icon: Icons.smart_toy_rounded,
            title: 'Conectar IA (MCP)',
            subtitle: 'Conecte sua IA ao Kuanto',
            route: RouteNames.mcpConnect,
          ),
          const Divider(),
          ListTile(
            leading: const NovoIconBox(icon: Icons.logout_rounded),
            title: const Text(
              'Sair da conta',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: const Text('Volta para a tela de login'),
            onTap: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Sair da conta?'),
                  content: const Text(
                    'Seus dados continuam salvos na sua conta. '
                    'Você entra de novo com e-mail e senha.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Sair'),
                    ),
                  ],
                ),
              );
              if (confirmed != true || !context.mounted) return;
              await ref.read(authControllerProvider.notifier).logout();
              if (context.mounted) context.go(RouteNames.login);
            },
          ),
        ],
      ),
    );
  }

  Widget _item(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String route,
    VoidCallback? before,
  }) {
    return ListTile(
      leading: NovoIconBox(icon: icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () {
        before?.call();
        context.push(route);
      },
    );
  }
}

/// Tela Funcionalidades: mapa honesto do que já funciona e do que depende
/// da Fase 1 do backend.
class FeaturesNovoPage extends StatelessWidget {
  const FeaturesNovoPage({super.key});

  @override
  Widget build(BuildContext context) {
    const items = <(IconData, String, String)>[
      (
        Icons.home_rounded,
        'Início estilo banco',
        'Saldo das contas, orçamento do mês, vencimentos, últimas movimentações e metas.',
      ),
      (
        Icons.add_circle_rounded,
        'Lançamento rápido',
        'Despesa, receita e transferência com teclado numérico, categoria sugerida, conta/cartão, quem pagou, divisão do casal, parcelado, recorrente, tag e observação.',
      ),
      (
        Icons.receipt_long_rounded,
        'Extrato',
        'Agrupado por dia, busca até por item da compra itemizada e filtros de período, pessoa, tipo, conta, cartão e categoria.',
      ),
      (
        Icons.people_outline_rounded,
        'Casal',
        'Dois perfis, compartilhado/individual, divisão 50/50 ou %, acerto do mês, orçamento da casa e metas conjuntas.',
      ),
      (
        Icons.account_balance_rounded,
        'Contas e transferências',
        'Saldo por conta e transferência sem virar receita/despesa.',
      ),
      (
        Icons.credit_card_rounded,
        'Cartões',
        'Fatura, fechamento, vencimento, limite, parcelas e pagar fatura.',
      ),
      (
        Icons.event_repeat_rounded,
        'Contas fixas e agenda',
        'Calendário do mês, marcar pago e pausar recorrente.',
      ),
      (
        Icons.pie_chart_rounded,
        'Orçamentos',
        'Limite por categoria, individual e do casal.',
      ),
      (
        Icons.bar_chart_rounded,
        'Relatórios',
        'Receita x despesa de 6 meses, gasto por categoria e maiores gastos.',
      ),
      (
        Icons.credit_score_rounded,
        'Dívidas',
        'Pagar parcela gerando despesa e compromisso dos próximos 6 meses.',
      ),
      (
        Icons.trending_up_rounded,
        'Patrimônio',
        'Contas + investimentos + cofres − dívidas, com aporte e resgate.',
      ),
      (
        Icons.savings_rounded,
        'Metas e cofres',
        'Reserva com alvo, prazo e cofre compartilhado do casal.',
      ),
      (
        Icons.cloud_sync_rounded,
        'Offline-first',
        'Funciona sem internet e sincroniza quando a conexão volta, sem perder lançamento.',
      ),
      (
        Icons.file_download_rounded,
        'Exportar JSON',
        'Backup completo em JSON, incluindo contas, dívidas, investimentos e acertos.',
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Funcionalidades')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Esta é a nova cara do Kuanto, no mesmo app e na mesma conta: '
              'teus dados e teu login continuam. Lançamentos, categorias, '
              'cartões, recorrentes, orçamento, metas e cofres sincronizam '
              'de verdade. Contas, dívidas, investimentos e acerto do casal '
              'já funcionam neste aparelho e viajam no backup/sync atual; '
              'a tabela própria no servidor entra numa próxima etapa.',
            ),
          ),
          for (final item in items)
            ListTile(
              leading: NovoIconBox(icon: item.$1),
              title: Text(
                item.$2,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(item.$3),
            ),
        ],
      ),
    );
  }
}

/// Configurações do Kuanto.
class SettingsNovoPage extends ConsumerWidget {
  const SettingsNovoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final novo = ref.watch(novoDataProvider).valueOrNull ?? const NovoData();
    final themeMode = ref.watch(themeModeProvider);
    final themeColor = ref.watch(themeColorProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ListTile(
            leading: const Icon(Icons.category_rounded),
            title: const Text('Categorias'),
            subtitle: const Text('Criar, editar e organizar categorias'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(RouteNames.categories),
          ),
          ListTile(
            leading: const Icon(Icons.sell_rounded),
            title: const Text('Tags'),
            subtitle: const Text('Viagem, centro de custo e etiquetas'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(RouteNames.tags),
          ),
          ListTile(
            leading: const Icon(Icons.people_outline_rounded),
            title: const Text('Perfil do casal'),
            subtitle: Text(
              '${novo.couple.meName} e ${novo.couple.partnerName} • '
              'divisão padrão '
              '${novo.couple.defaultSplitPercentMe.toStringAsFixed(0)}/'
              '${(100 - novo.couple.defaultSplitPercentMe).toStringAsFixed(0)}',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _editCouple(context, ref, novo),
          ),
          ListTile(
            leading: const Icon(Icons.people_alt_rounded),
            title: const Text('Compartilhamento do casal'),
            subtitle: const Text('Conectar o outro aparelho'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(RouteNames.sharing),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.brightness_6_rounded),
            title: Text('Tema'),
            subtitle: Text('Claro, escuro ou seguir o aparelho'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, label: Text('Aparelho')),
                ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                ButtonSegment(value: ThemeMode.dark, label: Text('Escuro')),
              ],
              selected: {themeMode},
              onSelectionChanged: (s) =>
                  ref.read(themeModeProvider.notifier).setThemeMode(s.first),
            ),
          ),
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Cor do app',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              children: [
                for (final color in kThemeSeedColors)
                  InkWell(
                    onTap: () =>
                        ref.read(themeColorProvider.notifier).setColor(color),
                    borderRadius: BorderRadius.circular(24),
                    child: CircleAvatar(
                      backgroundColor: color,
                      child: themeColor == color
                          ? const Icon(Icons.check_rounded, color: Colors.white)
                          : null,
                    ),
                  ),
              ],
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.file_download_rounded),
            title: const Text('Exportar JSON'),
            subtitle: const Text(
              'Backup completo para compartilhar ou guardar',
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              try {
                await BackupService().exportAndShareBackup();
              } catch (e) {
                if (context.mounted) {
                  novoSnack(context, 'Erro ao exportar: $e');
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.backup_rounded),
            title: const Text('Backup e restauração'),
            subtitle: const Text('Salvar cópia e restaurar neste aparelho'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(RouteNames.backup),
          ),
          ListTile(
            leading: const Icon(Icons.smart_toy_rounded),
            title: const Text('Conectar IA (MCP)'),
            subtitle: const Text('Mesmo motor do Kuanto antigo'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(RouteNames.mcpConnect),
          ),
        ],
      ),
    );
  }

  Future<void> _editCouple(
    BuildContext context,
    WidgetRef ref,
    NovoData novo,
  ) async {
    final me = TextEditingController(text: novo.couple.meName);
    final partner = TextEditingController(text: novo.couple.partnerName);
    var split = novo.couple.defaultSplitPercentMe;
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
                'Perfil do casal',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              NovoTextField(controller: me, label: 'Meu nome'),
              const SizedBox(height: 12),
              NovoTextField(controller: partner, label: 'Nome do parceiro(a)'),
              const SizedBox(height: 12),
              Text(
                'Divisão padrão dos gastos compartilhados: '
                'eu ${split.toStringAsFixed(0)}% • '
                'parceiro(a) ${(100 - split).toStringAsFixed(0)}%',
              ),
              Slider(
                value: split,
                min: 0,
                max: 100,
                divisions: 20,
                label: '${split.toStringAsFixed(0)}%',
                onChanged: (v) => setSheetState(() => split = v),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Salvar perfil'),
              ),
            ],
          ),
        ),
      ),
    );
    if (saved != true || !context.mounted) return;
    await ref
        .read(novoDataProvider.notifier)
        .setCouple(
          novo.couple.copyWith(
            meName: me.text.trim().isEmpty ? 'Eu' : me.text.trim(),
            partnerName: partner.text.trim().isEmpty
                ? 'Parceiro(a)'
                : partner.text.trim(),
            defaultSplitPercentMe: split,
          ),
        );
    if (context.mounted) novoSnack(context, 'Perfil do casal salvo.');
  }
}
