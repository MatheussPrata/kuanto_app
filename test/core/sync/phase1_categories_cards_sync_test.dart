import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/database/app_database.dart';
import 'package:kuanto_app/core/sync/sync_service.dart';

class _FakeDio extends Mock implements Dio {}

class _FakeDioClient extends Mock implements DioClient {}

class _FakeStorage extends Mock implements FlutterSecureStorage {}

const _categoryId = 'category-argb';
const _cardId = 'card-argb';
const _categoryColor = 0xFFFF6B6B;
const _cardColor = 0xFF8A05BE;

Response<dynamic> _ok(Object? data) => Response<dynamic>(
      data: data,
      statusCode: 200,
      requestOptions: RequestOptions(path: ApiEndpoints.sync),
    );

Future<void> _insertCategoryAndCard(AppDatabase db) async {
  await db.into(db.categories).insert(
        CategoriesCompanion.insert(
          id: _categoryId,
          name: 'Alimentação',
          color: _categoryColor,
          icon: 'restaurant',
          isSynced: const Value(false),
        ),
      );
  await db.into(db.creditCards).insert(
        CreditCardsCompanion.insert(
          id: _cardId,
          name: 'Nubank',
          color: _cardColor,
          lastFourDigits: const Value('1234'),
          brand: const Value('Mastercard'),
          isSynced: const Value(false),
        ),
      );
}

Map<String, dynamic> _serverPayload() => {
      'data': {
        'categories': [
          {
            'id': _categoryId,
            'name': 'Alimentação',
            'color': _categoryColor,
            'icon': 'restaurant',
            'isDefault': false,
            'isExpenseDefault': true,
            'sortOrder': 0,
          },
        ],
        'creditCards': [
          {
            'id': _cardId,
            'name': 'Nubank',
            'color': _cardColor,
            'lastFourDigits': '1234',
            'brand': 'Mastercard',
            'limitAmount': 5000.0,
            'closingDay': 10,
            'dueDay': 17,
            'isActive': true,
            'sortOrder': 0,
          },
        ],
        'serverTime': '2026-12-17T00:00:00.000Z',
      },
    };

Future<void> _expectCategoryAndCardRestored(AppDatabase db) async {
  final category = await (db.select(db.categories)
        ..where((row) => row.id.equals(_categoryId)))
      .getSingle();
  final card = await (db.select(db.creditCards)
        ..where((row) => row.id.equals(_cardId)))
      .getSingle();

  expect(category.name, 'Alimentação');
  expect(category.color, _categoryColor);
  expect(category.icon, 'restaurant');
  expect(category.isSynced, isTrue);
  expect(card.name, 'Nubank');
  expect(card.color, _cardColor);
  expect(card.lastFourDigits, '1234');
  expect(card.brand, 'Mastercard');
  expect(card.isSynced, isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _FakeDio dio;
  late _FakeDioClient dioClient;
  late _FakeStorage storage;
  late SyncService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dio = _FakeDio();
    dioClient = _FakeDioClient();
    storage = _FakeStorage();

    when(() => dioClient.dio).thenReturn(dio);
    when(() => storage.read(key: any(named: 'key')))
        .thenAnswer((_) async => null);

    service = SyncService(
      dioClient: dioClient,
      database: db,
      storage: storage,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('IDs recusados mantêm categoria e cartão pendentes e os reenvia',
      () async {
    await _insertCategoryAndCard(db);

    final payloads = <Map<String, dynamic>>[];
    when(() => dio.post(any(), data: any(named: 'data')))
        .thenAnswer((invocation) async {
      payloads.add(invocation.namedArguments[#data] as Map<String, dynamic>);
      return _ok({
        'data': {
          'synced': false,
          'failedIds': [_categoryId, _cardId],
        },
      });
    });

    final firstOutcome = await service.push();

    expect(firstOutcome.failed, 2);
    expect(payloads, hasLength(1));
    final firstCategories = payloads.single['categories'] as List;
    final firstCards = payloads.single['creditCards'] as List;
    expect(firstCategories.single['id'], _categoryId);
    expect(firstCategories.single['color'], _categoryColor);
    expect(firstCards.single['id'], _cardId);
    expect(firstCards.single['color'], _cardColor);

    var category = await (db.select(db.categories)
          ..where((row) => row.id.equals(_categoryId)))
        .getSingle();
    var card = await (db.select(db.creditCards)
          ..where((row) => row.id.equals(_cardId)))
        .getSingle();
    expect(category.isSynced, isFalse);
    expect(card.isSynced, isFalse);

    final secondOutcome = await service.push();

    expect(secondOutcome.failed, 2);
    expect(payloads, hasLength(2));
    final secondCategories = payloads.last['categories'] as List;
    final secondCards = payloads.last['creditCards'] as List;
    expect(secondCategories.single['id'], _categoryId);
    expect(secondCategories.single['color'], _categoryColor);
    expect(secondCards.single['id'], _cardId);
    expect(secondCards.single['color'], _cardColor);

    category = await (db.select(db.categories)
          ..where((row) => row.id.equals(_categoryId)))
        .getSingle();
    card = await (db.select(db.creditCards)
          ..where((row) => row.id.equals(_cardId)))
        .getSingle();
    expect(category.isSynced, isFalse);
    expect(card.isSynced, isFalse);
  });

  test('servidor sem failedIds marca categoria e cartão como sincronizados',
      () async {
    await _insertCategoryAndCard(db);

    when(() => dio.post(any(), data: any(named: 'data'))).thenAnswer(
      (_) async => _ok({
        'data': {'synced': true, 'failedIds': <String>[]},
      }),
    );

    final outcome = await service.push();

    expect(outcome.failed, 0);
    final category = await (db.select(db.categories)
          ..where((row) => row.id.equals(_categoryId)))
        .getSingle();
    final card = await (db.select(db.creditCards)
          ..where((row) => row.id.equals(_cardId)))
        .getSingle();
    expect(category.isSynced, isTrue);
    expect(category.color, _categoryColor);
    expect(card.isSynced, isTrue);
    expect(card.color, _cardColor);
  });

  test('restore e pullDelta preservam cores ARGB após reinstalação', () async {
    expect(await db.select(db.categories).get(), isEmpty);
    expect(await db.select(db.creditCards).get(), isEmpty);

    when(() => dio.get(
          any(),
          queryParameters: any(named: 'queryParameters'),
        )).thenAnswer((_) async => _ok(_serverPayload()));

    final restored = await service.restore();

    expect(restored.pulled, 2);
    await _expectCategoryAndCardRestored(db);

    await db.clearAllData();
    expect(await db.select(db.categories).get(), isEmpty);
    expect(await db.select(db.creditCards).get(), isEmpty);

    final delta = await service.pullDelta();

    expect(delta.pulled, 2);
    await _expectCategoryAndCardRestored(db);
  });
}
