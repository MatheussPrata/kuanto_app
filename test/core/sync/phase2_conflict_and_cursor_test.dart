import 'dart:convert';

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

Response<dynamic> _ok(Object? data) => Response<dynamic>(
      data: data,
      statusCode: 200,
      requestOptions: RequestOptions(path: ApiEndpoints.sync),
    );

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

  test('conflito do servidor mantém transação pendente em lastIssues', () async {
    const txId = 'tx-conflict';
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: txId,
            userId: 'user-1',
            amount: 10,
            description: 'Conflito',
            date: DateTime(2026, 12, 17),
            createdAt: DateTime(2026, 12, 17),
            updatedAt: DateTime(2026, 12, 17),
            isSynced: const Value(false),
          ),
        );

    Map<String, dynamic>? sent;
    when(() => dio.post(any(), data: any(named: 'data')))
        .thenAnswer((invocation) async {
      sent = invocation.namedArguments[#data] as Map<String, dynamic>;
      return _ok({
        'data': {
          'synced': false,
          'failedIds': <String>[],
          'conflicts': [
            {
              'entityType': 'transaction',
              'id': txId,
              'reason': 'stale_version',
            }
          ],
        }
      });
    });

    final outcome = await service.push();

    final transaction = await (db.select(db.transactions)
          ..where((t) => t.id.equals(txId)))
        .getSingle();
    expect(transaction.isSynced, isFalse);
    expect(outcome.failed, 1);
    expect(service.lastIssues, hasLength(1));
    expect(service.lastIssues.single.entityType, 'transaction');
    expect(service.lastIssues.single.id, txId);
    expect(service.lastIssues.single.reason, 'stale_version');

    final sentTransaction = (sent!['transactions'] as List).single
        as Map<String, dynamic>;
    expect(sentTransaction['updatedAt'], isNotNull);
    expect(sentTransaction['baseUpdatedAt'],
        sentTransaction['updatedAt']);
  });

  test('pullDelta não avança cursor quando versão do servidor é pulada',
      () async {
    const txId = 'tx-local-pending';
    const cursorKey = 'sync_last_pull_local';
    const oldCursor = '2026-12-16T00:00:00.000Z';
    const newCursor = '2026-12-17T00:00:00.000Z';

    SharedPreferences.setMockInitialValues({cursorKey: oldCursor});

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: txId,
            userId: 'user-1',
            amount: 1,
            description: 'Local pendente',
            date: DateTime(2026, 12, 17),
            createdAt: DateTime(2026, 12, 17),
            updatedAt: DateTime(2026, 12, 17),
            isSynced: const Value(false),
          ),
        );

    final payload = {
      'data': {
        'transactions': [
          {
            'id': txId,
            'userId': 'user-1',
            'amount': 999,
            'description': 'Versão do servidor',
            'date': '2026-12-17T00:00:00.000Z',
            'createdAt': '2026-12-17T00:00:00.000Z',
            'updatedAt': '2026-12-18T00:00:00.000Z',
          }
        ],
        'serverTime': newCursor,
      }
    };

    when(() => dio.get(
          any(),
          queryParameters: any(named: 'queryParameters'),
        )).thenAnswer((_) async => _ok(jsonDecode(jsonEncode(payload))));

    final outcome = await service.pullDelta();

    expect(outcome.skipped, isTrue);
    expect(outcome.pulled, 0);

    final local = await (db.select(db.transactions)
          ..where((t) => t.id.equals(txId)))
        .getSingle();
    expect(local.isSynced, isFalse);
    expect(local.description, 'Local pendente');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(cursorKey), oldCursor);
  });
}
