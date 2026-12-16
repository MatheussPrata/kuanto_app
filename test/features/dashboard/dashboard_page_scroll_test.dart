import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/notifications/notification_permission_service.dart';
import 'package:kuanto_app/core/notifications/notification_permissions_provider.dart';
import 'package:kuanto_app/features/auth/provider/auth_provider.dart';
import 'package:kuanto_app/features/capture_notifications/provider/captured_transactions_provider.dart';
import 'package:kuanto_app/features/credit_cards/models/credit_card_model.dart';
import 'package:kuanto_app/features/credit_cards/provider/credit_cards_provider.dart';
import 'package:kuanto_app/features/credit_cards/repository/credit_cards_repository.dart';
import 'package:kuanto_app/features/dashboard/data/dashboard_snapshot.dart';
import 'package:kuanto_app/features/dashboard/models/monthly_spending_forecast.dart';
import 'package:kuanto_app/features/dashboard/provider/monthly_spending_forecast_provider.dart';
import 'package:kuanto_app/features/dashboard/ui/pages/dashboard_page.dart';
import 'package:kuanto_app/features/insights/models/insights_models.dart';
import 'package:kuanto_app/features/insights/provider/insights_provider.dart';
import 'package:kuanto_app/features/insights/provider/monthly_wrapped_provider.dart';
import 'package:kuanto_app/features/planning/models/planning_models.dart';
import 'package:kuanto_app/features/planning/provider/planning_provider.dart';
import 'package:kuanto_app/features/planning/repository/planning_repository.dart';
import 'package:kuanto_app/features/recurring/models/recurring_models.dart'
    show RecurringTransaction;
import 'package:kuanto_app/features/recurring/provider/recurring_provider.dart';
import 'package:kuanto_app/features/recurring/repository/recurring_repository.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart'
    show MonthlyStats, PaymentMethods, Transaction;
import 'package:kuanto_app/features/transactions/provider/transactions_provider.dart';
import 'package:kuanto_app/features/transactions/ui/widgets/card_group_tile.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockPlanningRepository extends Mock implements PlanningRepository {}

class _MockRecurringRepository extends Mock implements RecurringRepository {}

class _MockCreditCardsRepository extends Mock
    implements CreditCardsRepository {}

db.Transaction _toDbTransaction(Transaction transaction) {
  return db.Transaction(
    id: transaction.id,
    userId: transaction.userId,
    amount: transaction.amount,
    description: transaction.description,
    date: transaction.date,
    categoryId: transaction.categoryId,
    subcategoryId: transaction.subcategoryId,
    creditCardId: transaction.creditCardId,
    paymentMethod: transaction.paymentMethod,
    isExpense: transaction.isExpense,
    isInstallment: transaction.isInstallment,
    installmentNumber: transaction.installmentNumber,
    totalInstallments: transaction.totalInstallments,
    installmentGroupId: transaction.installmentGroupId,
    isPaid: transaction.isPaid,
    notes: transaction.notes,
    ownerId: transaction.ownerId,
    partnerSynced: transaction.partnerSynced,
    createdAt: transaction.createdAt,
    updatedAt: transaction.updatedAt,
    isSynced: transaction.isSynced,
    reminderEnabled: transaction.reminderEnabled,
    receiptId: transaction.receiptId,
    tagId: transaction.tagId,
  );
}

void main() {
  final month = DateTime(2026, 11, 1);
  final now = DateTime.now();
  final plan = BudgetPlan(
    id: 'plan-1',
    userId: 'user-1',
    month: month,
    monthlyBudget: 0,
    manualIncome: 0,
    categories: const <CategoryBudget>[],
    createdAt: month,
    updatedAt: month,
  );
  final transactions = [
    for (var i = 0; i < 15; i++)
      Transaction(
        id: 'tx-$i',
        userId: 'user-1',
        amount: 10.0 + i,
        description: 'Lançamento ${i + 1}',
        date: DateTime(month.year, month.month, 10),
        isExpense: i.isEven,
        createdAt: DateTime(month.year, month.month, 10),
        updatedAt: DateTime(month.year, month.month, 10),
      ),
  ];

  late _MockPlanningRepository planningRepository;
  late _MockRecurringRepository recurringRepository;
  late _MockCreditCardsRepository creditCardsRepository;

  setUpAll(() {
    registerFallbackValue(DateTime(2026, 1, 1));
    registerFallbackValue(BudgetScope.individual);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      monthlyWrappedSeenKey(previousClosedMonth()): true,
    });

    planningRepository = _MockPlanningRepository();
    when(
      () => planningRepository.getOrCreatePlanForMonth(
        any(),
        scope: any(named: 'scope'),
      ),
    ).thenAnswer((_) async => plan);

    recurringRepository = _MockRecurringRepository();
    when(
      () => recurringRepository.getRecurring(
        forceRefresh: any(named: 'forceRefresh'),
      ),
    ).thenAnswer((_) async => const <RecurringTransaction>[]);

    creditCardsRepository = _MockCreditCardsRepository();
    when(() => creditCardsRepository.getCreditCards())
        .thenAnswer((_) async => const <CreditCardItem>[]);
  });

  Widget buildApp({
    List<Transaction>? txList,
    List<CreditCardItem> cards = const <CreditCardItem>[],
  }) {
    final sourceTransactions = txList ?? transactions;
    when(() => creditCardsRepository.getCreditCards())
        .thenAnswer((_) async => cards);
    when(() => creditCardsRepository.getCardTransactions(any()))
        .thenAnswer((invocation) async {
      final cardId = invocation.positionalArguments.first as String;
      return [
        for (final t in sourceTransactions)
          if (t.creditCardId == cardId) _toDbTransaction(t),
      ];
    });
    when(
      () => creditCardsRepository.getCardTransactions(
        any(),
        month: any(named: 'month'),
      ),
    ).thenAnswer((invocation) async {
      final cardId = invocation.positionalArguments.first as String;
      return [
        for (final t in sourceTransactions)
          if (t.creditCardId == cardId) _toDbTransaction(t),
      ];
    });

    return ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(null),
        selectedMonthProvider.overrideWith((ref) => month),
        monthTransactionsProvider.overrideWith((ref) async => sourceTransactions),
        creditCardsRepositoryProvider.overrideWithValue(creditCardsRepository),
        dashboardSnapshotProvider.overrideWith((ref) async => null),
        notificationPermissionsProvider.overrideWith(
          (ref) async => const NotificationPermissions(
            status: NotificationPermissionStatus.granted,
            canScheduleExact: true,
            exactAlarmsSupported: true,
          ),
        ),
        pendingCapturesCountProvider.overrideWith(
          (ref) => Stream<int>.value(0),
        ),
        recentMonthlyStatsProvider.overrideWith(
          (ref) async => const <MonthlyStats>[],
        ),
        planningRepositoryProvider.overrideWithValue(planningRepository),
        monthSpentTotalProvider.overrideWith((ref) async => 0.0),
        recurringRepositoryProvider.overrideWithValue(recurringRepository),
        cardsWithSpentProvider(DateTime(now.year, now.month))
            .overrideWith((ref) async => const <CardWithSpent>[]),
        dashboardInsightsProvider.overrideWith(
          (ref) async => const DashboardInsights.empty(),
        ),
        monthlySpendingForecastProvider.overrideWith(
          (ref) async => MonthSpendingForecast(
            month: month,
            expectedIncome: 0,
            actualIncomeSoFar: 0,
            nonCardSpentSoFar: 0,
            openInvoicesTotal: 0,
            paidInvoicesTotal: 0,
            pendingRecurringExpenses: 0,
            reserveAmount: 0,
            totalCommitted: 0,
            availableForRestOfMonth: 0,
            dailySafeLimit: 0,
            daysRemaining: 0,
            totalDaysInMonth: 30,
            isPastMonth: false,
            isFutureMonth: false,
            isOverBudget: false,
            openInvoices: const <OpenInvoiceSummary>[],
          ),
        ),
      ],
      child: const MaterialApp(home: DashboardPage()),
    );
  }

  testWidgets('resumo e lançamentos rolam juntos no mesmo CustomScrollView',
      (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.byType(CustomScrollView), findsOneWidget);
    expect(find.text('Saldo do mês'), findsOneWidget);
    final summaryTopBefore = tester.getTopLeft(find.text('Saldo do mês')).dy;

    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Lançamento 15'),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();

    final summary = find.text('Saldo do mês');
    if (summary.evaluate().isNotEmpty) {
      final top = tester.getTopLeft(summary).dy;
      expect(top, lessThan(summaryTopBefore));
      expect(top, lessThan(0));
    }

    expect(find.text('Lançamento 15'), findsOneWidget);
  });

  testWidgets(
      'agrupa compras de cartões diferentes e abre o extrato ao tocar',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final nubank = CreditCardItem(
      id: 'card-nubank',
      name: 'Nubank',
      color: 0xFF820AD1,
      lastFourDigits: '1234',
    );
    final inter = CreditCardItem(
      id: 'card-inter',
      name: 'Inter',
      color: 0xFFFF7A00,
      lastFourDigits: '4321',
    );

    DateTime at(int day) => DateTime(month.year, month.month, day);

    final cardTransactions = [
      Transaction(
        id: 'nubank-1',
        userId: 'user-1',
        amount: 100,
        description: 'Compra Nubank 1',
        date: at(10),
        creditCardId: nubank.id,
        paymentMethod: PaymentMethods.creditCard,
        createdAt: at(10),
        updatedAt: at(10),
      ),
      Transaction(
        id: 'nubank-2',
        userId: 'user-1',
        amount: 50,
        description: 'Compra Nubank 2',
        date: at(9),
        creditCardId: nubank.id,
        paymentMethod: PaymentMethods.creditCard,
        createdAt: at(9),
        updatedAt: at(9),
      ),
      Transaction(
        id: 'inter-1',
        userId: 'user-1',
        amount: 80,
        description: 'Compra Inter 1',
        date: at(8),
        creditCardId: inter.id,
        paymentMethod: PaymentMethods.creditCard,
        createdAt: at(8),
        updatedAt: at(8),
      ),
      Transaction(
        id: 'pix-1',
        userId: 'user-1',
        amount: 30,
        description: 'Compra Pix',
        date: at(7),
        paymentMethod: PaymentMethods.pix,
        createdAt: at(7),
        updatedAt: at(7),
      ),
    ];

    await tester.pumpWidget(
      buildApp(txList: cardTransactions, cards: [nubank, inter]),
    );
    await tester.pumpAndSettle();

    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );

    await tester.scrollUntilVisible(
      find.text('Nubank'),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();

    final nubankTile = find.ancestor(
      of: find.text('Nubank'),
      matching: find.byType(CardGroupTile),
    );
    expect(nubankTile, findsOneWidget);
    expect(
      find.descendant(
        of: nubankTile,
        matching: find.textContaining(RegExp(r'150,00')),
      ),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.text('Inter'),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();

    final interTile = find.ancestor(
      of: find.text('Inter'),
      matching: find.byType(CardGroupTile),
    );
    expect(interTile, findsOneWidget);
    expect(
      find.descendant(
        of: interTile,
        matching: find.textContaining(RegExp(r'80,00')),
      ),
      findsOneWidget,
    );
    expect(find.byType(CardGroupTile), findsNWidgets(2));

    expect(find.text('Compra Nubank 1'), findsNothing);
    expect(find.text('Compra Nubank 2'), findsNothing);
    expect(find.text('Compra Inter 1'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Compra Pix'),
      300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Compra Pix'), findsOneWidget);
    expect(find.text('Compra Nubank 1'), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Nubank'),
      -300,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.ancestor(
        of: find.text('Nubank'),
        matching: find.byType(CardGroupTile),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Compra Nubank 1'), findsOneWidget);
    expect(find.text('Compra Nubank 2'), findsOneWidget);
    expect(find.text('Compra Inter 1'), findsNothing);
  });
}
