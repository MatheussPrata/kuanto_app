import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/design_system/design_system.dart';
import 'package:kuanto_app/core/notifications/notification_permission_service.dart';
import 'package:kuanto_app/core/notifications/notification_permissions_provider.dart';
import 'package:kuanto_app/core/router/app_router.dart';
import 'package:kuanto_app/core/sync/sync_events_client.dart';
import 'package:kuanto_app/core/sync/sync_provider.dart';
import 'package:kuanto_app/features/capture_notifications/models/captured_transaction_model.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/capture_notifications/services/share_capture_channel_service.dart';
import 'package:kuanto_app/features/novo/ui/casal_novo_page.dart';
import 'package:kuanto_app/features/novo/ui/extrato_novo_page.dart';
import 'package:kuanto_app/features/novo/ui/home_novo_page.dart';
import 'package:kuanto_app/features/novo/ui/mais_novo_page.dart';
import 'package:kuanto_app/features/novo/ui/quick_entry_novo_page.dart';
import 'package:kuanto_app/features/home_widgets/models/home_widget_models.dart';
import 'package:kuanto_app/features/home_widgets/services/home_widget_service.dart';
import 'package:kuanto_app/features/imports/services/pdf_statement_parser_service.dart';
import 'package:kuanto_app/features/navigation/provider/navigation_provider.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/recurring/services/recurring_generator_service.dart';
import 'package:kuanto_app/features/reports/ui/pages/reports_page.dart';
import 'package:kuanto_app/features/sharing/provider/sharing_provider.dart';
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/transactions/services/transaction_reminder_service.dart';
import 'package:kuanto_app/features/vaults/provider/vaults_provider.dart';

/// Main application shell.
///
/// The four primary screens live inside an [IndexedStack] so their state and
/// scroll position are preserved while the user switches tabs. Only the
/// selected index changes, which keeps rebuilds scoped to the shell and the
/// active tab.
class MainShellPage extends ConsumerStatefulWidget {
  const MainShellPage({super.key});

  static const List<Widget> _pages = [
    HomeNovoPage(),
    ExtratoNovoPage(),
    CasalNovoPage(),
    MaisNovoPage(),
  ];

  @override
  ConsumerState<MainShellPage> createState() => _MainShellPageState();
}

class _LazyIndexedStack extends StatefulWidget {
  const _LazyIndexedStack({required this.index, required this.children});

  final int index;
  final List<Widget> children;

  @override
  State<_LazyIndexedStack> createState() => _LazyIndexedStackState();
}

class _LazyIndexedStackState extends State<_LazyIndexedStack> {
  final Set<int> _loaded = {0};

  @override
  void didUpdateWidget(covariant _LazyIndexedStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loaded.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _loaded.contains(i) ? widget.children[i] : const SizedBox.shrink(),
      ],
    );
  }
}

class _MainShellPageState extends ConsumerState<MainShellPage>
    with WidgetsBindingObserver {
  StreamSubscription<WidgetLaunchAction>? _widgetActionSub;
  StreamSubscription<SharedContentPayload>? _sharedContentSub;
  StreamSubscription<SyncRemoteEvent>? _syncEventsSub;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;
  Timer? _sseDebounce;
  Timer? _syncFallbackTimer;
  DateTime? _lastResumePull;
  bool _wasOffline = false;
  String _activeNetworkSignature = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startSyncFallbackTimer();
    _widgetActionSub =
        HomeWidgetService.instance.actions.listen(_handleWidgetAction);
    _listenSharedContent();
    _listenConnectivity();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_consumeInitialWidgetAction());
      // Deixa a UI ler o banco local primeiro (offline-first).
      // Logo apos o 1o frame, dispara sync incremental + SSE em paralelo.
      Future<void>.delayed(const Duration(milliseconds: 200), () {
        if (!mounted) return;
        _startRealtimeSync();
        unawaited(_initializeNotificationsAndSync());
      });
      // Consome eventual comprovante compartilhado no cold start.
      unawaited(_consumeInitialSharedContent());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _syncFallbackTimer?.cancel();
    _sseDebounce?.cancel();
    unawaited(_syncEventsSub?.cancel());
    unawaited(_connectivitySub?.cancel());
    ref.read(syncEventsClientProvider).stop();
    unawaited(_widgetActionSub?.cancel());
    unawaited(_sharedContentSub?.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      _startSyncFallbackTimer();
      final client = ref.read(syncEventsClientProvider);
      if (!client.isHealthy) {
        client.reconnect();
      } else {
        client.start();
      }
      final now = DateTime.now();
      final shouldPull =
          _lastResumePull == null ||
          now.difference(_lastResumePull!) >= const Duration(seconds: 3);
      if (shouldPull) {
        _lastResumePull = now;
        unawaited(_onAppResumed());
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _syncFallbackTimer?.cancel();
      _syncFallbackTimer = null;
      ref.read(syncEventsClientProvider).stop();
    }
  }

  /// Fallback leve em foreground: so age quando o SSE esta doente.
  void _startSyncFallbackTimer() {
    if (_syncFallbackTimer?.isActive ?? false) return;
    _syncFallbackTimer?.cancel();
    _syncFallbackTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (!mounted) return;
      final client = ref.read(syncEventsClientProvider);
      if (client.isHealthy) return;
      unawaited(runDeltaSync(ref));
      client.reconnect();
    });
  }

  void _runSharingSyncInBackground() {
    unawaited(() async {
      try {
        await runSharingSync(ref);
      } catch (_) {}
    }());
  }

  void _startRealtimeSync() {
    final client = ref.read(syncEventsClientProvider);
    _syncEventsSub ??= client.events.listen((event) {
      if (!mounted || !event.isDataChanged) return;
      if (event.entity == 'vault') {
        // Cofres nao dependem do delta sync: invalida ja para refletir o
        // lancamento do parceiro/agente sem esperar pulled > 0.
        ref
          ..invalidate(vaultsListProvider)
          ..invalidate(vaultDetailProvider);
        return;
      }
      _sseDebounce?.cancel();
      _sseDebounce = Timer(const Duration(milliseconds: 300), () {
        if (mounted) {
          unawaited(runDeltaSync(ref));
          _runSharingSyncInBackground();
        }
      });
    });
    client.start();
  }

  void _listenConnectivity() {
    try {
      _connectivitySub = Connectivity().onConnectivityChanged.listen((results) {
        if (!mounted) return;
        final active = results
            .where((r) => r != ConnectivityResult.none)
            .map((r) => r.name)
            .toList()
          ..sort();
        final signature = active.join(',');
        final isOffline = active.isEmpty;
        final wasOffline = _wasOffline;
        final previousSignature = _activeNetworkSignature;

        _activeNetworkSignature = signature;
        if (isOffline) {
          _wasOffline = true;
          return;
        }

        _wasOffline = false;
        final networkChanged =
            previousSignature.isNotEmpty && previousSignature != signature;
        if (wasOffline || networkChanged) {
          unawaited(_onConnectivityRestored());
        }
      });
    } catch (_) {
      // Fallback silencioso em ambientes de teste sem plugin de conectividade.
    }
  }

  Future<void> _onAppResumed() async {
    try {
      await runDeltaSync(ref);
      await runSharingSync(ref);
    } catch (_) {}
  }

  Future<void> _onConnectivityRestored() async {
    try {
      if (!mounted) return;
      ref.read(syncEventsClientProvider).reconnect();
      await runDeltaSync(ref);
      await runSharingSync(ref);
    } catch (_) {}
  }

  Future<void> _consumeInitialWidgetAction() async {
    final action = await HomeWidgetService.instance.consumeInitialAction();
    if (action != null && mounted) {
      _handleWidgetAction(action);
    }
  }

  void _handleWidgetAction(WidgetLaunchAction action) {
    if (!mounted) return;
    switch (action.route) {
      case 'add_expense':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            context.push(
              RouteNames.transactionForm,
              extra: {'isEditing': false, 'isExpense': true},
            ),
          );
        });
      case 'add_income':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            context.push(
              RouteNames.transactionForm,
              extra: {'isEditing': false, 'isExpense': false},
            ),
          );
        });
      case 'scan_receipt':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(context.push(RouteNames.receiptScanner));
        });
      case 'reports':
        if (action.period != null) {
          ref.read(reportPeriodProvider.notifier).state = action.period!
              .toReportPeriod();
          if (action.period == HomeWidgetPeriod.month) {
            final now = DateTime.now();
            ref.read(selectedMonthProvider.notifier).state = DateTime(
              now.year,
              now.month,
              1,
            );
          }
        }
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.reports;
        context.go(RouteNames.dashboard);
      case 'planning':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.planning;
        context.go(RouteNames.dashboard);
      case 'cards':
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.cards;
        context.go(RouteNames.dashboard);
      default:
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
        context.go(RouteNames.dashboard);
    }
  }

  Future<void> _initializeNotificationsAndSync() async {
    var totalGenerated = 0;
    try {
      await NotificationPermissionService.instance.requestOnceIfNeverPrompted();
      if (!mounted) return;
      ref.invalidate(notificationPermissionsProvider);

      final genBeforeSync = await ref
          .read(recurringGeneratorServiceProvider)
          .generateDueTransactions();
      totalGenerated += genBeforeSync.generatedCount;
      if (!mounted) return;

      await TransactionReminderService.instance.syncAllFromDatabase(
        db.AppDatabase(),
      );

      if (mounted) {
        final now = DateTime.now();
        for (final scope in BudgetScope.values) {
          ref
              .read(planningRepositoryProvider)
              .checkAndCreateAlertsInBackground(month: now, scope: scope);
        }
      }
    } catch (_) {}

    await _silentSync();

    try {
      if (!mounted) return;
      final genAfterSync = await ref
          .read(recurringGeneratorServiceProvider)
          .generateDueTransactions();
      totalGenerated += genAfterSync.generatedCount;
      if (totalGenerated > 0 && mounted) {
        invalidateSyncedData(ref);
        final now = DateTime.now();
        for (final scope in BudgetScope.values) {
          ref
              .read(planningRepositoryProvider)
              .checkAndCreateAlertsInBackground(month: now, scope: scope);
        }
      }
      if (mounted) {
        HomeWidgetService.instance.scheduleSync();
      }
    } catch (_) {}
  }

  Future<void> _silentSync() async {
    try {
      // Restaura num aparelho vazio e envia o que ficou pendente.
      await runStartupSync(ref);
      await runSharingSync(ref);
      if (mounted) {
        unawaited(
          TransactionReminderService.instance.syncAllFromDatabase(
            db.AppDatabase(),
          ),
        );
      }
    } catch (_) {
      // Offline or not configured: local data continues to work.
    }
  }

  void _listenSharedContent() {
    try {
      final service = ref.read(shareCaptureChannelServiceProvider);
      _sharedContentSub = service.onSharedContent.listen(
        _handleSharedContent,
        onError: (_) {},
      );
    } catch (_) {
      // Fallback silencioso fora do Android/emuladores sem plugin.
    }
  }

  Future<void> _consumeInitialSharedContent() async {
    try {
      final service = ref.read(shareCaptureChannelServiceProvider);
      final payload = await service.consumeInitialSharedContent();
      if (payload == null || !mounted) return;
      await _handleSharedContentAsync(payload);
    } catch (_) {
      // Falha silenciosa: o usuário pode colar o comprovante manualmente.
    }
  }

  void _handleSharedContent(SharedContentPayload payload) {
    if (!mounted) return;
    unawaited(_handleSharedContentAsync(payload));
  }

  Future<void> _handleSharedContentAsync(SharedContentPayload payload) async {
    if (!mounted) return;
    final filePath = payload.filePath;
    final isPdf =
        payload.mimeType == 'application/pdf' ||
        (payload.fileName?.toLowerCase().endsWith('.pdf') ?? false) ||
        (filePath?.toLowerCase().endsWith('.pdf') ?? false);

    if (isPdf && filePath != null && filePath.isNotEmpty) {
      try {
        final file = File(filePath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          final fileName = (payload.fileName?.isNotEmpty == true)
              ? payload.fileName!
              : filePath.split('/').last;
          final extractedText = PdfStatementParserService.extractText(bytes);
          final parsedStatement = PdfStatementParserService.parseText(
            extractedText,
            fileName,
          );

          if (parsedStatement.transactions.isNotEmpty && mounted) {
            unawaited(
              context.push(
                RouteNames.imports,
                extra: {'filePath': filePath, 'fileName': fileName},
              ),
            );
            return;
          }

          // PDF sem lista de fatura (ex.: comprovante único de Pix em PDF):
          // tenta extrair como comprovante compartilhado usando o texto do PDF.
          if (extractedText.trim().isNotEmpty) {
            await _ingestAndRoute(
              subject: payload.subject,
              text: extractedText,
              fileName: fileName,
              mimeType: payload.mimeType,
            );
            return;
          }
        }
      } catch (_) {
        // Segue para fallback padrão abaixo.
      }
    }

    await _ingestAndRoute(
      subject: payload.subject,
      text: payload.bestText,
      fileName: payload.fileName,
      mimeType: payload.mimeType,
    );
  }

  Future<void> _ingestAndRoute({
    String? subject,
    String? text,
    String? fileName,
    String? mimeType,
  }) async {
    try {
      final capture = await ingestSharedContent(
        ref,
        subject: subject,
        text: text,
        fileName: fileName,
        mimeType: mimeType,
      );
      if (capture == null || !mounted) return;
      _routeAfterSharedCapture(capture);
    } catch (_) {}
  }

  void _routeAfterSharedCapture(CapturedTransaction capture) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (capture.amount > 0) {
      context.push(RouteNames.captureReview);
      messenger.showSnackBar(
        SnackBar(content: Text('Comprovante recebido: ${capture.description}')),
      );
    } else {
      // Imagem/PDF sem valor detectável: abre formulário para completar.
      context.push(
        RouteNames.transactionForm,
        extra: {
          'isEditing': false,
          'isExpense': capture.isExpense,
          'capturedTransaction': capture,
        },
      );
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Comprovante recebido. Informe o valor para continuar.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = ref.watch(bottomNavIndexProvider);
    final unreadAlerts = ref.watch(unreadAlertCountProvider);
    final k = context.kuanto;
    final c = k.colors;

    void selectTab(int index) {
      if (index == selectedIndex) return;
      HapticFeedback.selectionClick();
      ref.read(bottomNavIndexProvider.notifier).state = index;
    }

    return PopScope(
      // On secondary tabs, back returns to the home tab before exiting.
      canPop: selectedIndex == AppTab.home,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(bottomNavIndexProvider.notifier).state = AppTab.home;
      },
      child: Scaffold(
        extendBody: true,
        body: _LazyIndexedStack(
          index: selectedIndex,
          children: MainShellPage._pages,
        ),
        floatingActionButton: Semantics(
          button: true,
          label: 'Novo registro',
          child: SizedBox(
            width: 56,
            height: 56,
            child: FloatingActionButton(
              heroTag: 'kuanto-shell-fab',
              tooltip: 'Novo registro',
              backgroundColor: c.brandPrimary,
              foregroundColor: c.textOnBrand,
              elevation: 4,
              shape: const CircleBorder(),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const QuickEntryNovoPage(),
                ),
              ),
              child: const Icon(Icons.add_rounded, size: 28),
            ),
          ),
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        bottomNavigationBar: BottomAppBar(
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          color: c.surface1,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          notchMargin: 8,
          shape: const CircularNotchedRectangle(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: c.borderSubtle)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _ShellNavItem(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home_rounded,
                  label: 'Início',
                  selected: selectedIndex == AppTab.home,
                  onTap: () => selectTab(AppTab.home),
                ),
                _ShellNavItem(
                  icon: Icons.receipt_long_outlined,
                  selectedIcon: Icons.receipt_long_rounded,
                  label: 'Extrato',
                  selected: selectedIndex == AppTab.extrato,
                  onTap: () => selectTab(AppTab.extrato),
                ),
                const SizedBox(width: 52),
                _ShellNavItem(
                  icon: Icons.favorite_border_rounded,
                  selectedIcon: Icons.favorite_rounded,
                  label: 'Casal',
                  selected: selectedIndex == AppTab.casal,
                  onTap: () => selectTab(AppTab.casal),
                ),
                _ShellNavItem(
                  icon: Icons.grid_view_outlined,
                  selectedIcon: Icons.grid_view_rounded,
                  label: 'Mais',
                  badgeCount: unreadAlerts,
                  selected: selectedIndex == AppTab.more,
                  onTap: () => selectTab(AppTab.more),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShellNavItem extends StatelessWidget {
  const _ShellNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final k = context.kuanto;
    final c = k.colors;
    final fg = selected ? c.brandPrimary : c.textSecondary;

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkResponse(
          onTap: onTap,
          radius: 28,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? c.brandPrimaryContainer
                          : Colors.transparent,
                      borderRadius: k.radius.fullBorder,
                    ),
                    child: Icon(
                      selected ? selectedIcon : icon,
                      size: 22,
                      color: fg,
                    ),
                  ),
                  if (badgeCount > 0)
                    Positioned(
                      right: 2,
                      top: -2,
                      child: KuantoBadge(count: badgeCount),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: k.typography.caption.copyWith(
                  color: fg,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
