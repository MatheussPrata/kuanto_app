import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/core/sync/sync_service.dart';

final _syncPendingProvider =
    FutureProvider.family<List<_SyncPendingItem>, int>((ref, _) async {
  final database = db.AppDatabase();
  final service = SyncService.instance;
  return _loadPendingItems(database, service.lastIssues);
});

class SyncPendingPage extends ConsumerStatefulWidget {
  const SyncPendingPage({super.key});

  @override
  ConsumerState<SyncPendingPage> createState() => _SyncPendingPageState();
}

class _SyncPendingPageState extends ConsumerState<SyncPendingPage> {
  int _reloadToken = 0;
  bool _busy = false;

  void _refresh() {
    setState(() => _reloadToken++);
  }

  Future<void> _syncNow() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await runFullRestore(ref);
      if (!mounted) return;
      _refresh();
      messenger.showSnackBar(SnackBar(content: Text(outcome.summary)));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erro ao sincronizar: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendPending() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await ref.read(syncServiceProvider).push();
      if (!mounted) return;
      _refresh();
      messenger.showSnackBar(SnackBar(content: Text(outcome.summary)));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erro ao reenviar: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final pendingAsync = ref.watch(_syncPendingProvider(_reloadToken));
    final syncStatus = ref.watch(syncStatusProvider);
    final lastSync = syncStatus.lastSyncedAt ?? SyncService.instance.lastSuccessfulSyncAt;
    final reconcileWarning = SyncService.instance.lastReconcileWarning;
    final reconcileInfo = SyncService.instance.lastReconcileInfo;

    return Scaffold(
      appBar: AppBar(title: const Text('Pendências de sync')),
      body: pendingAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erro ao carregar: $e')),
        data: (items) {
          final conflicts = items.where((i) => i.isConflict).toList();
          final pending = items.where((i) => !i.isConflict).toList();

          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  children: [
                    if (reconcileWarning != null) ...[
                      _ReconcileWarningCard(message: reconcileWarning),
                      const SizedBox(height: 16),
                    ],
                    _SummaryCard(
                      lastSyncLabel: _formatDateTime(lastSync),
                      pendingCount: pending.length,
                      conflictCount: conflicts.length,
                      reconcileInfo: reconcileInfo,
                    ),
                    const SizedBox(height: 16),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.cloud_done_outlined,
                                size: 48, color: c.brandPrimary),
                            const SizedBox(height: 12),
                            Text(
                              'Nenhuma pendência de sincronização',
                              style: k.typography.h3
                                  .copyWith(color: c.textPrimary),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    if (conflicts.isNotEmpty) ...[
                      _SectionHeader(
                        title: 'Em conflito',
                        count: conflicts.length,
                        icon: Icons.warning_amber_outlined,
                        color: c.warning,
                      ),
                      const SizedBox(height: 8),
                      _ItemsCard(
                        items: conflicts,
                        isConflictSection: true,
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (pending.isNotEmpty) ...[
                      _SectionHeader(
                        title: 'Pendentes de envio',
                        count: pending.length,
                        icon: Icons.cloud_upload_outlined,
                        color: c.textSecondary,
                      ),
                      const SizedBox(height: 8),
                      _ItemsCard(
                        items: pending,
                        isConflictSection: false,
                      ),
                    ],
                  ],
                ),
              ),
              _ActionBar(
                busy: _busy,
                onSyncNow: _syncNow,
                onResendPending: _resendPending,
              ),
            ],
          );
        },
      ),
    );
  }
}

String _formatDateTime(DateTime? value) {
  if (value == null) return 'Ainda não sincronizado';
  final local = value.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}';
}

class _ReconcileWarningCard extends StatelessWidget {
  const _ReconcileWarningCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.warningContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.warning),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_outlined, color: c.warning, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: k.typography.bodyMd.copyWith(color: c.warning),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.lastSyncLabel,
    required this.pendingCount,
    required this.conflictCount,
    this.reconcileInfo,
  });

  final String lastSyncLabel;
  final int pendingCount;
  final int conflictCount;
  final String? reconcileInfo;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.sync_outlined, color: c.brandPrimary, size: 20),
              const SizedBox(width: 8),
              Text(
                'Status da sincronização',
                style: k.typography.labelLg.copyWith(color: c.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Último sync com sucesso',
            style: k.typography.caption.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 2),
          Text(
            lastSyncLabel,
            style: k.typography.bodyMd.copyWith(color: c.textPrimary),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MetricTile(
                  label: 'Pendentes de envio',
                  value: '$pendingCount',
                  valueColor: c.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricTile(
                  label: 'Em conflito',
                  value: '$conflictCount',
                  valueColor: conflictCount > 0 ? c.warning : c.textPrimary,
                ),
              ),
            ],
          ),
          if (reconcileInfo != null) ...[
            const SizedBox(height: 12),
            Text(
              reconcileInfo!,
              style: k.typography.caption.copyWith(color: c.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: k.typography.h2.copyWith(color: valueColor),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: k.typography.caption.copyWith(color: c.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.icon,
    required this.color,
  });

  final String title;
  final int count;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: k.typography.labelLg.copyWith(color: c.textPrimary),
        ),
        const SizedBox(width: 8),
        Text(
          '$count',
          style: k.typography.caption.copyWith(color: c.textSecondary),
        ),
      ],
    );
  }
}

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({
    required this.items,
    required this.isConflictSection,
  });

  final List<_SyncPendingItem> items;
  final bool isConflictSection;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.surface1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isConflictSection ? c.warning : c.borderSubtle,
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            _PendingTile(item: items[i]),
            if (i != items.length - 1)
              Divider(height: 1, color: c.borderSubtle),
          ],
        ],
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.item});

  final _SyncPendingItem item;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final isConflict = item.isConflict;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isConflict ? c.warningContainer : c.surface2,
        child: Icon(
          isConflict ? Icons.warning_amber_outlined : Icons.cloud_upload_outlined,
          color: isConflict ? c.warning : c.textSecondary,
          size: 20,
        ),
      ),
      title: Text(
        item.label,
        style: k.typography.bodyMd.copyWith(color: c.textPrimary),
      ),
      subtitle: Text(
        item.reason,
        style: k.typography.caption.copyWith(
          color: isConflict ? c.warning : c.textSecondary,
        ),
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.busy,
    required this.onSyncNow,
    required this.onResendPending,
  });

  final bool busy;
  final VoidCallback onSyncNow;
  final VoidCallback onResendPending;

  @override
  Widget build(BuildContext context) {
    final c = context.kuanto.colors;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: c.surface1,
          border: Border(top: BorderSide(color: c.borderSubtle)),
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : onResendPending,
                icon: busy
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.brandPrimary,
                        ),
                      )
                    : const Icon(Icons.upload_outlined),
                label: const Text('Reenviar pendentes'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: busy ? null : onSyncNow,
                icon: const Icon(Icons.sync),
                label: const Text('Sincronizar e reconciliar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<List<_SyncPendingItem>> _loadPendingItems(
  db.AppDatabase database,
  List<SyncPendingIssue> issues,
) async {
  final issueByKey = {
    for (final issue in issues) '${issue.entityType}:${issue.id}': issue
  };

  final items = <_SyncPendingItem>[];

  final transactions = await (database.select(database.transactions)
        ..where((t) => t.isSynced.equals(false)))
      .get();
  for (final t in transactions) {
    final issue = issueByKey['transaction:${t.id}'];
    items.add(_SyncPendingItem(
      entityType: 'transaction',
      id: t.id,
      label: t.description.isEmpty ? 'Transação' : t.description,
      reason: _reasonFor(issue, issues, 'transaction', t.id),
    ));
  }

  final categories = await (database.select(database.categories)
        ..where((t) => t.isSynced.equals(false)))
      .get();
  for (final category in categories) {
    items.add(_SyncPendingItem(
      entityType: 'category',
      id: category.id,
      label: category.name,
      reason: _reasonFor(
          issueByKey['category:${category.id}'], issues, 'category', category.id),
    ));
  }

  final cards = await (database.select(database.creditCards)
        ..where((t) => t.isSynced.equals(false)))
      .get();
  for (final card in cards) {
    items.add(_SyncPendingItem(
      entityType: 'creditCard',
      id: card.id,
      label: card.name,
      reason: _reasonFor(
          issueByKey['creditCard:${card.id}'], issues, 'creditCard', card.id),
    ));
  }

  return items;
}

String _reasonFor(
  SyncPendingIssue? issue,
  List<SyncPendingIssue> issues,
  String entityType,
  String id,
) {
  final selected = issue ??
      (issues.isEmpty
          ? null
          : issues.firstWhere(
              (i) => i.id == id && i.entityType == entityType,
              orElse: () => const SyncPendingIssue(
                entityType: '',
                id: '',
                reason: '',
              ),
            ));
  if (selected == null || selected.reason.isEmpty) return 'Aguardando envio';
  if (selected.reason == 'stale_version' ||
      selected.reason.toLowerCase().contains('conflict')) {
    return 'Versão defasada (conflito com servidor)';
  }
  if (selected.reason == 'rejected_by_server') return 'Recusado pelo servidor';
  return selected.reason;
}

class _SyncPendingItem {
  const _SyncPendingItem({
    required this.entityType,
    required this.id,
    required this.label,
    required this.reason,
  });

  final String entityType;
  final String id;
  final String label;
  final String reason;

  bool get isConflict =>
      reason == 'Versão defasada (conflito com servidor)' ||
      reason == 'Recusado pelo servidor';
}
