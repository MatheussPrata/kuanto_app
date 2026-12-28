import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/database/app_database.dart';
import 'package:kuanto_app/core/sync/sync_service.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDio extends Mock implements Dio {}

class _FakeDioClient extends Mock implements DioClient {}

class _FakeStorage extends Mock implements FlutterSecureStorage {}

Response<dynamic> _ok(Object? data) => Response<dynamic>(
      data: data,
      statusCode: 200,
      requestOptions: RequestOptions(path: ApiEndpoints.sync),
    );

Map<String, dynamic> _transactionPayload(String id) => {
      'data': {
        'transactions': [
          {
            'id': id,
            'userId': 'user-1',
            'amount': 10.0,
            'description': 'Lancamento $id',
            'date': '2026-11-06T00:00:00.000Z',
            'createdAt': '2026-11-06T00:00:00.000Z',
            'updatedAt': '2026-11-06T00:00:00.000Z',
          }
        ],
        'serverTime': '2026-11-06T00:00:00.000Z',
      },
    };

void main() {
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

  test('pullDelta durante pull em voo repete e soma os itens puxados',
      () async {
    var calls = 0;
    final firstGetStarted = Completer<void>();
    final firstResponse = Completer<Response<dynamic>>();

    when(
      () => dio.get(
        any(),
        queryParameters: any(named: 'queryParameters'),
      ),
    ).thenAnswer((_) {
      calls++;
      if (calls == 1) {
        if (!firstGetStarted.isCompleted) firstGetStarted.complete();
        return firstResponse.future;
      }
      return Future<Response<dynamic>>.value(
        _ok(_transactionPayload('tx-second')),
      );
    });

    final firstPull = service.pullDelta();
    await firstGetStarted.future;

    // Um evento SSE chega enquanto o primeiro GET ainda esta em voo.
    final secondPull = service.pullDelta();

    firstResponse.complete(_ok(_transactionPayload('tx-first')));

    final firstOutcome = await firstPull;
    final secondOutcome = await secondPull;

    expect(calls, 2);
    expect(firstOutcome.pulled, 2);
    expect(secondOutcome.pulled, 2);

    final ids = (await db.select(db.transactions).get()).map((t) => t.id);
    expect(ids, containsAll(<String>['tx-first', 'tx-second']));
  });
}
