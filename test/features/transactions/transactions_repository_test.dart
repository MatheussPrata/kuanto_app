import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:uuid/uuid.dart';

import 'package:kuanto_app/core/database/app_database.dart' as db;
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:kuanto_app/features/transactions/models/transaction_models.dart';
import 'package:kuanto_app/features/transactions/repository/transactions_repository.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late db.AppDatabase database;
  late _MockSyncService syncService;
  late TransactionsRepository repository;

  setUp(() {
    database = db.AppDatabase.forTesting(NativeDatabase.memory());
    syncService = _MockSyncService();
    when(() => syncService.push())
        .thenAnswer((_) async => const SyncOutcome());
    when(() => syncService.tombstone(any(), any()))
        .thenAnswer((_) async {});

    repository = TransactionsRepository(
      database: database,
      syncService: syncService,
      uuid: const Uuid(),
    );
  });

  tearDown(() async {
    await database.close();
  });

  Transaction base({
    double amount = 100,
    DateTime? date,
    String? creditCardId,
  }) {
    final now = DateTime(2026, 1, 1);
    return Transaction(
      id: 'base-tx',
      userId: 'user-1',
      amount: amount,
      description: 'Compra parcelada',
      date: date ?? DateTime(2026, 1, 15),
      creditCardId: creditCardId,
      isExpense: true,
      createdAt: now,
      updatedAt: now,
    );
  }

  double centsOf(double value) => (value * 100).round() / 100;

  group('createInstallmentGroup - _addMonths (negative offsets)', () {
    test('Jan/2025 -1 month lands in Dec/2024, not Dec/2025', () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 30, date: DateTime(2025, 1, 15)),
        baseDate: DateTime(2025, 1, 15),
        currentInstallment: 2,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[0].date, DateTime(2024, 12, 15));
      expect(created[1].date, DateTime(2025, 1, 15));
      expect(created[2].date, DateTime(2025, 2, 15));
    });

    test('Mar/2025 -2 months lands in Jan/2025 and -3 in Dec/2024', () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 40, date: DateTime(2025, 3, 15)),
        baseDate: DateTime(2025, 3, 15),
        currentInstallment: 3,
        totalInstallments: 4,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[0].date, DateTime(2025, 1, 15));
      expect(created[1].date, DateTime(2025, 2, 15));
      expect(created[2].date, DateTime(2025, 3, 15));
      expect(created[3].date, DateTime(2025, 4, 15));
    });

    test('forward offsets cross the year boundary (Dec + 1 -> Jan next year)',
        () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 30, date: DateTime(2025, 12, 15)),
        baseDate: DateTime(2025, 12, 15),
        currentInstallment: 1,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[0].date, DateTime(2025, 12, 15));
      expect(created[1].date, DateTime(2026, 1, 15));
      expect(created[2].date, DateTime(2026, 2, 15));
    });

    test('day is clamped to the last day of a shorter target month', () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 30, date: DateTime(2025, 1, 31)),
        baseDate: DateTime(2025, 1, 31),
        currentInstallment: 1,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[0].date, DateTime(2025, 1, 31));
      expect(created[1].date, DateTime(2025, 2, 28));
      expect(created[2].date, DateTime(2025, 3, 31));
    });

    test('leap year: Jan 31 2024 + 1 month clamps to Feb 29', () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 30, date: DateTime(2024, 1, 31)),
        baseDate: DateTime(2024, 1, 31),
        currentInstallment: 1,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[1].date, DateTime(2024, 2, 29));
      expect(created[2].date, DateTime(2024, 3, 31));
    });

    test('leap year backwards: Mar 31 2024 -1 month clamps to Feb 29',
        () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 30, date: DateTime(2024, 3, 31)),
        baseDate: DateTime(2024, 3, 31),
        currentInstallment: 2,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[0].date, DateTime(2024, 2, 29));
      expect(created[1].date, DateTime(2024, 3, 31));
      expect(created[2].date, DateTime(2024, 4, 30));
    });

    test('non-leap Feb 28 stays 28 and Mar 31 -1 month goes to Feb 28',
        () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 30, date: DateTime(2025, 3, 31)),
        baseDate: DateTime(2025, 3, 31),
        currentInstallment: 2,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[0].date, DateTime(2025, 2, 28));
    });

    test('negative offset across multiple years (Jan/2025 -13 months)',
        () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 150, date: DateTime(2025, 1, 15)),
        baseDate: DateTime(2025, 1, 15),
        currentInstallment: 14,
        totalInstallments: 24,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created.first.date, DateTime(2023, 12, 15));
      expect(created[1].date, DateTime(2024, 1, 15));
      expect(created[12].date, DateTime(2024, 12, 15));
      expect(created[13].date, DateTime(2025, 1, 15));
    });

    test('positive offset across multiple years (Dez/2025 +13 months)',
        () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 150, date: DateTime(2025, 12, 15)),
        baseDate: DateTime(2025, 12, 15),
        currentInstallment: 1,
        totalInstallments: 24,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created[0].date, DateTime(2025, 12, 15));
      expect(created[1].date, DateTime(2026, 1, 15));
      expect(created[13].date, DateTime(2027, 1, 15));
      expect(created[23].date, DateTime(2027, 11, 15));
    });
  });

  group('createInstallmentGroup - exact cent distribution', () {
    test('100.00 / 3 -> 33.34, 33.33, 33.33 (sum = 100.00)', () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 100.00),
        baseDate: DateTime(2026, 1, 15),
        currentInstallment: 1,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created.map((t) => centsOf(t.amount)).toList(),
          [33.34, 33.33, 33.33]);
      final sum = created.fold<double>(0, (s, t) => s + centsOf(t.amount));
      expect(centsOf(sum), 100.00);

      final persisted = await repository.getTransactions();
      final persistedSum =
          persisted.fold<double>(0, (s, t) => s + centsOf(t.amount));
      expect(persisted, hasLength(3));
      expect(centsOf(persistedSum), 100.00);
    });

    test('10.00 / 6 -> 1.70, 1.66, 1.66, 1.66, 1.66, 1.66 (sum = 10.00)',
        () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 10.00),
        baseDate: DateTime(2026, 1, 15),
        currentInstallment: 1,
        totalInstallments: 6,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      // 1000 cents / 6 = 166 remainder 4 -> remainder lands on the 1st.
      expect(created.map((t) => centsOf(t.amount)).toList(),
          [1.70, 1.66, 1.66, 1.66, 1.66, 1.66]);
      final sum = created.fold<double>(0, (s, t) => s + centsOf(t.amount));
      expect(centsOf(sum), 10.00);
    });

    test('remainder always lands on the 1st installment', () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 100.01),
        baseDate: DateTime(2026, 1, 15),
        currentInstallment: 2,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      // 10001 cents / 3 = 3333 remainder 2 -> 33.35, 33.33, 33.33
      expect(created.map((t) => centsOf(t.amount)).toList(),
          [33.35, 33.33, 33.33]);
    });

    test('exact division has no remainder adjustment', () async {
      final created = await repository.createInstallmentGroup(
        base: base(amount: 99.99),
        baseDate: DateTime(2026, 1, 15),
        currentInstallment: 1,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created.map((t) => centsOf(t.amount)).toList(),
          [33.33, 33.33, 33.33]);
    });
  });

  group('createTransaction - exact cent distribution', () {
    test('transaction with installments also sums to the exact total',
        () async {
      final now = DateTime(2026, 1, 15);
      final created = await repository.createTransaction(
        Transaction(
          id: '',
          userId: 'user-1',
          amount: 100.00,
          description: 'TV',
          date: DateTime(2026, 1, 15),
          isExpense: true,
          isInstallment: true,
          totalInstallments: 3,
          createdAt: now,
          updatedAt: now,
        ),
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created.map((t) => centsOf(t.amount)).toList(),
          [33.34, 33.33, 33.33]);
      final sum = created.fold<double>(0, (s, t) => s + centsOf(t.amount));
      expect(centsOf(sum), 100.00);
    });

    test('10.00 / 6 via createTransaction', () async {
      final now = DateTime(2026, 1, 15);
      final created = await repository.createTransaction(
        Transaction(
          id: '',
          userId: 'user-1',
          amount: 10.00,
          description: 'Livro',
          date: DateTime(2026, 1, 15),
          isExpense: true,
          isInstallment: true,
          totalInstallments: 6,
          createdAt: now,
          updatedAt: now,
        ),
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      expect(created.map((t) => centsOf(t.amount)).toList(),
          [1.70, 1.66, 1.66, 1.66, 1.66, 1.66]);
    });
  });

  group('createInstallmentGroup - credit card cycle', () {
    test('future installments use the card cycle when a card is present',
        () async {
      await database.into(database.creditCards).insert(
            db.CreditCardsCompanion.insert(
              id: 'card-1',
              name: 'Nubank',
              color: 0xFF8A05BE,
              closingDay: const Value(25),
            ),
          );

      // Purchase after closing day (26th, closing 25) -> 1st invoice is Dec.
      final created = await repository.createInstallmentGroup(
        base: base(
          amount: 300,
          date: DateTime(2026, 11, 26),
          creditCardId: 'card-1',
        ),
        baseDate: DateTime(2026, 11, 26),
        currentInstallment: 1,
        totalInstallments: 3,
      );

      created.sort((a, b) => a.installmentNumber.compareTo(b.installmentNumber));
      // 1st stays on the purchase date; 2nd/3rd follow the cycle helper
      // (each falling inside the next invoice cycle: Dec 26..Jan 25 and Jan 26..Feb 25).
      expect(created[0].date, DateTime(2026, 11, 26));
      expect(created[1].date, DateTime(2026, 12, 26));
      expect(created[2].date, DateTime(2027, 1, 26));
    });
  });
}
