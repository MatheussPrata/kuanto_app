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

  Future<void> _syncNow() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await runFullRestore(ref);
      if (!mounted) return;
      setState(() => _reloadToken++);
      messenger.showSnackBar(SnackBar(content: Text(outcome.summary)));
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Erro ao sincronizar: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final pendingAsync = ref.watch(_syncPendingProvider(_reloadToken));

    return Scaffold(
      appBar: AppBar(title: const Text('Pendências de sync')),
      body: pendingAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Erro ao carregar: $e')),
        data: (items) {
          if (items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_done_outlined,
                        size: 48, color: c.brandPrimary),
                    const SizedBox(height: 12),
                    Text('Nenhuma pendência de sincronização',
                        style: k.typography.h3.copyWith(color: c.textPrimary),
                        textAlign: TextAlign.center),
                  ],
                ),
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Icon(Icons.pending_actions_outlined, color: c.brandPrimary),
                    const SizedBox(width: 8),
                    Text(
                      items.length == 1
                          ? '1 item pendente'
                          : '${items.length} itens pendentes',
                      style: k.typography.bodyMd.copyWith(color: c.textPrimary),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final isConflict = item.isConflict;
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor:
                            isConflict ? c.warningContainer : c.surface2,
                        child: Icon(
                          isConflict
                              ? Icons.warning_amber_outlined
                              : Icons.cloud_upload_outlined,
                          color: isConflict ? c.warning : c.textSecondary,
                          size: 20,
                        ),
                      ),
                      title: Text(item.label,
                          style: k.typography.bodyMd
                              .copyWith(color: c.textPrimary)),
                      subtitle: Text(
                        item.reason,
                        style: k.typography.caption
                            .copyWith(color: c.textSecondary),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _syncNow,
        icon: const Icon(Icons.sync),
        label: const Text('Sincronizar agora'),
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
