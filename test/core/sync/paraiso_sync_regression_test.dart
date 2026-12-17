import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/database/app_database.dart';
import 'package:kuanto_app/core/sync/sync_service.dart';

class _FakeDio extends Mock implements Dio {}

class _FakeDioClient extends Mock implements DioClient {}

class _FakeStorage extends Mock implements FlutterSecureStorage {}

Response<dynamic> _ok(Object? data, String path) => Response<dynamic>(
      data: data,
      statusCode: 200,
      requestOptions: RequestOptions(path: path),
    );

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

  group('Regressão caso Paraíso', () {
    test(
        'pullDelta atualiza transação existente pelo mesmo ID (valor/data) sem duplicar nem apagar outras',
        () async {
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'paraiso-6',
              userId: 'user-1',
              amount: 29.17,
              description: 'PARAISO DAS CAMAS (6/12)',
              date: DateTime(2026, 12, 19),
              createdAt: DateTime(2026, 6, 1),
              updatedAt: DateTime(2026, 12, 1),
              isSynced: const Value(true),
            ),
          );
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'outra-intacta',
              userId: 'user-1',
              amount: 10.0,
              description: 'Outra transação',
              date: DateTime(2026, 12, 10),
              createdAt: DateTime(2026, 12, 10),
              updatedAt: DateTime(2026, 12, 10),
              isSynced: const Value(true),
            ),
          );

      when(() => dio.get(any(), queryParameters: any(named: 'queryParameters')))
          .thenAnswer(
        (_) async => _ok(
          {
            'data': {
              'transactions': [
                {
                  'id': 'paraiso-6',
                  'userId': 'user-1',
                  'amount': 350.00,
                  'description': 'PARAISO DAS CAMAS (6/12)',
                  'date': '2026-12-20T00:00:00.000Z',
                  'isExpense': true,
                  'createdAt': '2026-06-01T00:00:00.000Z',
                  'updatedAt': '2026-12-20T12:00:00.000Z',
                }
              ],
            }
          },
          ApiEndpoints.sync,
        ),
      );

      await service.pullDelta();

      final paraiso = await (db.select(db.transactions)
            ..where((t) => t.id.equals('paraiso-6')))
          .getSingle();
      expect(paraiso.amount, 350.00);
      expect(paraiso.date, DateTime(2026, 12, 20));
      expect(paraiso.description, 'PARAISO DAS CAMAS (6/12)');

      final outra = await (db.select(db.transactions)
            ..where((t) => t.id.equals('outra-intacta')))
          .getSingle();
      expect(outra.amount, 10.0);
      expect(outra.description, 'Outra transação');

      final all = await db.select(db.transactions).get();
      expect(all, hasLength(2));
    });

    test(
        'restore full pull reconcilia órfão local substituído no servidor sem apagar transações intactas',
        () async {
      // 9 transações sincronizadas intactas
      for (var i = 1; i <= 9; i++) {
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                id: 'tx-$i',
                userId: 'user-1',
                amount: i.toDouble(),
                description: 'Transação $i',
                date: DateTime(2026, 12, i),
                createdAt: DateTime(2026, 12, 1),
                updatedAt: DateTime(2026, 12, 1),
                isSynced: const Value(true),
              ),
            );
      }
      // órfão local (ID antigo) que foi substituído no servidor
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'old-paraiso-6',
              userId: 'user-1',
              amount: 29.17,
              description: 'PARAISO DAS CAMAS (6/12)',
              date: DateTime(2026, 12, 19),
              createdAt: DateTime(2026, 6, 1),
              updatedAt: DateTime(2026, 12, 1),
              isSynced: const Value(true),
            ),
          );

      final serverTransactions = <Map<String, dynamic>>[
        for (var i = 1; i <= 9; i++)
          {
            'id': 'tx-$i',
            'userId': 'user-1',
            'amount': i.toDouble(),
            'description': 'Transação $i',
            'date': '2026-12-${i.toString().padLeft(2, '0')}T00:00:00.000Z',
            'isExpense': true,
            'createdAt': '2026-12-01T00:00:00.000Z',
            'updatedAt': '2026-12-01T00:00:00.000Z',
          },
        {
          'id': '81e6e41c-582a-4e2f-b926-8897368f2bac',
          'userId': 'user-1',
          'amount': 350.00,
          'description': 'PARAISO DAS CAMAS (6/12)',
          'date': '2026-12-20T00:00:00.000Z',
          'isExpense': true,
          'createdAt': '2026-06-01T00:00:00.000Z',
          'updatedAt': '2026-12-20T12:00:00.000Z',
        },
      ];

      when(() => dio.get(any(), queryParameters: any(named: 'queryParameters')))
          .thenAnswer(
        (_) async => _ok(
          {
            'data': {
              'incremental': false,
              'transactions': serverTransactions,
            }
          },
          ApiEndpoints.sync,
        ),
      );

      await service.restore();

      final old = await (db.select(db.transactions)
            ..where((t) => t.id.equals('old-paraiso-6')))
          .get();
      expect(old, isEmpty);

      final replacement = await (db.select(db.transactions)
            ..where((t) =>
                t.id.equals('81e6e41c-582a-4e2f-b926-8897368f2bac')))
          .getSingle();
      expect(replacement.amount, 350.00);
      expect(replacement.date, DateTime(2026, 12, 20));
      expect(replacement.description, 'PARAISO DAS CAMAS (6/12)');

      for (var i = 1; i <= 9; i++) {
        final tx = await (db.select(db.transactions)
              ..where((t) => t.id.equals('tx-$i')))
            .getSingle();
        expect(tx.amount, i.toDouble());
      }

      final all = await db.select(db.transactions).get();
      expect(all, hasLength(10));
    });

    test(
        'pullForStartup na 1a abertura apos atualizar faz full pull e reconcilia orfao; depois volta ao delta',
        () async {
      SharedPreferences.setMockInitialValues({
        'sync_last_pull_user-1': '2026-12-17T16:47:44Z',
      });
      when(() => storage.read(key: StorageKeys.userId))
          .thenAnswer((_) async => 'user-1');

      // 9 transações sincronizadas intactas
      for (var i = 1; i <= 9; i++) {
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                id: 'tx-$i',
                userId: 'user-1',
                amount: i.toDouble(),
                description: 'Transação $i',
                date: DateTime(2026, 12, i),
                createdAt: DateTime(2026, 12, 1),
                updatedAt: DateTime(2026, 12, 1),
                isSynced: const Value(true),
              ),
            );
      }
      // órfão local (ID antigo) substituído no servidor
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'old-paraiso-6',
              userId: 'user-1',
              amount: 29.17,
              description: 'PARAISO DAS CAMAS (6/12)',
              date: DateTime(2026, 12, 19),
              createdAt: DateTime(2026, 6, 1),
              updatedAt: DateTime(2026, 12, 1),
              isSynced: const Value(true),
            ),
          );

      final serverTransactions = <Map<String, dynamic>>[
        for (var i = 1; i <= 9; i++)
          {
            'id': 'tx-$i',
            'userId': 'user-1',
            'amount': i.toDouble(),
            'description': 'Transação $i',
            'date': '2026-12-${i.toString().padLeft(2, '0')}T00:00:00.000Z',
            'isExpense': true,
            'createdAt': '2026-12-01T00:00:00.000Z',
            'updatedAt': '2026-12-01T00:00:00.000Z',
          },
        {
          'id': '81e6e41c-582a-4e2f-b926-8897368f2bac',
          'userId': 'user-1',
          'amount': 350.00,
          'description': 'PARAISO DAS CAMAS (6/12)',
          'date': '2026-12-20T00:00:00.000Z',
          'isExpense': true,
          'createdAt': '2026-06-01T00:00:00.000Z',
          'updatedAt': '2026-12-20T12:00:00.000Z',
        },
      ];

      final queryParameters = <Map<String, dynamic>?>[];
      when(() => dio.get(any(), queryParameters: any(named: 'queryParameters')))
          .thenAnswer((invocation) async {
        queryParameters.add(
          invocation.namedArguments[#queryParameters] as Map<String, dynamic>?,
        );
        return _ok(
          {
            'data': {
              'incremental': false,
              'serverTime': '2026-12-17T17:00:00.000Z',
              'transactions': serverTransactions,
            }
          },
          ApiEndpoints.sync,
        );
      });

      await service.pullForStartup();

      // 1) Na 1a abertura apos atualizar: GET /api/sync SEM 'since' (full pull).
      expect(queryParameters, hasLength(1));
      expect(
        queryParameters.first == null ||
            !queryParameters.first!.containsKey('since'),
        isTrue,
      );

      // 2) Orfao removido, substituto presente e as 9 intactas.
      final old = await (db.select(db.transactions)
            ..where((t) => t.id.equals('old-paraiso-6')))
          .get();
      expect(old, isEmpty);

      final replacement = await (db.select(db.transactions)
            ..where((t) =>
                t.id.equals('81e6e41c-582a-4e2f-b926-8897368f2bac')))
          .getSingle();
      expect(replacement.amount, 350.00);
      expect(replacement.date, DateTime(2026, 12, 20));

      for (var i = 1; i <= 9; i++) {
        final tx = await (db.select(db.transactions)
              ..where((t) => t.id.equals('tx-$i')))
            .getSingle();
        expect(tx.amount, i.toDouble());
      }
      expect(await db.select(db.transactions).get(), hasLength(10));

      // 3) Sem bloqueio: warning nulo e info regista a remocao.
      expect(service.lastReconcileWarning, isNull);
      expect(service.lastReconcileInfo, isNotNull);
      expect(service.lastReconcileInfo, contains('removido'));

      // 4) 2a abertura ja usa GET /api/sync?since=... (delta rapido normal).
      await service.pullForStartup();
      expect(queryParameters, hasLength(2));
      expect(queryParameters[1], isNotNull);
      expect(queryParameters[1]!['since'], '2026-12-17T17:00:00.000Z');
    });
  });

  group('Trava anti-faxina', () {
    test(
        'restore full pull não apaga locais quando servidor retorna vazio ou remove >20% de >=5',
        () async {
      for (var i = 1; i <= 10; i++) {
        await db.into(db.transactions).insert(
              TransactionsCompanion.insert(
                id: 'keep-$i',
                userId: 'user-1',
                amount: i.toDouble(),
                description: 'Manter $i',
                date: DateTime(2026, 11, i),
                createdAt: DateTime(2026, 11, 1),
                updatedAt: DateTime(2026, 11, 1),
                isSynced: const Value(true),
              ),
            );
      }

      // Caso A: servidor retorna lista vazia; Caso B: retorna apenas 2 itens (< 80% dos 10)
      var call = 0;
      when(() => dio.get(any(), queryParameters: any(named: 'queryParameters')))
          .thenAnswer((_) async {
        call++;
        if (call == 1) {
          return _ok(
            {
              'data': {
                'incremental': false,
                'transactions': <dynamic>[],
              }
            },
            ApiEndpoints.sync,
          );
        }
        return _ok(
          {
            'data': {
              'incremental': false,
              'transactions': [
                {
                  'id': 'keep-1',
                  'userId': 'user-1',
                  'amount': 1.0,
                  'description': 'Manter 1',
                  'date': '2026-11-01T00:00:00.000Z',
                  'isExpense': true,
                  'createdAt': '2026-11-01T00:00:00.000Z',
                  'updatedAt': '2026-11-01T00:00:00.000Z',
                },
                {
                  'id': 'keep-2',
                  'userId': 'user-1',
                  'amount': 2.0,
                  'description': 'Manter 2',
                  'date': '2026-11-02T00:00:00.000Z',
                  'isExpense': true,
                  'createdAt': '2026-11-01T00:00:00.000Z',
                  'updatedAt': '2026-11-01T00:00:00.000Z',
                },
              ],
            }
          },
          ApiEndpoints.sync,
        );
      });

      final outcomeEmpty = await service.restore();
      var all = await db.select(db.transactions).get();
      expect(all, hasLength(10));
      final msgEmpty = (outcomeEmpty.message ?? '').toLowerCase();
      expect(msgEmpty.contains('segur') || msgEmpty.contains('bloque') || msgEmpty.contains('faxina'), isTrue);
      expect(service.lastReconcileWarning, isNotNull);
      expect(service.lastReconcileWarning!.toLowerCase(), contains('bloque'));
      for (var i = 1; i <= 10; i++) {
        final tx = await (db.select(db.transactions)
              ..where((t) => t.id.equals('keep-$i')))
            .get();
        expect(tx, hasLength(1));
      }

      final outcomePartial = await service.restore();
      all = await db.select(db.transactions).get();
      expect(all, hasLength(10));
      final msgPartial = (outcomePartial.message ?? '').toLowerCase();
      expect(msgPartial.contains('segur') || msgPartial.contains('bloque') || msgPartial.contains('faxina'), isTrue);
      expect(service.lastReconcileWarning, isNotNull);
      expect(service.lastReconcileWarning!.toLowerCase(), contains('bloque'));
      for (var i = 1; i <= 10; i++) {
        final tx = await (db.select(db.transactions)
              ..where((t) => t.id.equals('keep-$i')))
            .get();
        expect(tx, hasLength(1));
      }
    });
  });

  group('baseUpdatedAt e isPaid', () {
    test('push envia baseUpdatedAt vindo do updatedAt do pull (não DateTime.now)',
        () async {
      when(() => dio.get(any(), queryParameters: any(named: 'queryParameters')))
          .thenAnswer(
        (_) async => _ok(
          {
            'data': {
              'transactions': [
                {
                  'id': 'tx-base',
                  'userId': 'user-1',
                  'amount': 50.0,
                  'description': 'Conta',
                  'date': '2026-12-10T00:00:00.000Z',
                  'isExpense': true,
                  'createdAt': '2026-12-01T00:00:00.000Z',
                  'updatedAt': '2026-12-17T16:14:53.000Z',
                }
              ],
            }
          },
          ApiEndpoints.sync,
        ),
      );

      await service.pullDelta();

      // edição local
      await (db.update(db.transactions)
            ..where((t) => t.id.equals('tx-base')))
          .write(
        TransactionsCompanion(
          description: const Value('Conta editada'),
          updatedAt: Value(DateTime.now()),
          isSynced: const Value(false),
        ),
      );

      Map<String, dynamic>? sent;
      when(() => dio.post(any(), data: any(named: 'data')))
          .thenAnswer((invocation) async {
        sent = invocation.namedArguments[#data] as Map<String, dynamic>;
        return _ok(
          {'data': {'synced': true, 'failedIds': <String>[]}},
          ApiEndpoints.sync,
        );
      });

      await service.push();

      expect(sent, isNotNull);
      final json = (sent!['transactions'] as List).first as Map;
      expect(json['id'], 'tx-base');
      expect(json['baseUpdatedAt'], '2026-12-17T16:14:53.000Z');
    });

    test('isPaid trafega nos dois sentidos (push e pull)', () async {
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'tx-paid',
              userId: 'user-1',
              amount: 88.0,
              description: 'Conta de luz',
              date: DateTime(2026, 12, 20),
              createdAt: DateTime(2026, 12, 1),
              updatedAt: DateTime(2026, 12, 1),
              isPaid: const Value(false),
              isSynced: const Value(false),
            ),
          );

      Map<String, dynamic>? sent;
      when(() => dio.post(any(), data: any(named: 'data')))
          .thenAnswer((invocation) async {
        sent = invocation.namedArguments[#data] as Map<String, dynamic>;
        return _ok(
          {'data': {'synced': true, 'failedIds': <String>[]}},
          ApiEndpoints.sync,
        );
      });

      await service.push();

      expect(sent, isNotNull);
      final pushed = (sent!['transactions'] as List).first as Map;
      expect(pushed['id'], 'tx-paid');
      expect(pushed['isPaid'], isFalse);

      // Agora servidor manda a mesma transação como paga, com updatedAt mais novo
      when(() => dio.get(any(), queryParameters: any(named: 'queryParameters')))
          .thenAnswer(
        (_) async => _ok(
          {
            'data': {
              'transactions': [
                {
                  'id': 'tx-paid',
                  'userId': 'user-1',
                  'amount': 88.0,
                  'description': 'Conta de luz',
                  'date': '2026-12-20T00:00:00.000Z',
                  'isExpense': true,
                  'isPaid': true,
                  'createdAt': '2026-12-01T00:00:00.000Z',
                  'updatedAt': '2026-12-21T00:00:00.000Z',
                }
              ],
            }
          },
          ApiEndpoints.sync,
        ),
      );

      await service.pullDelta();

      final local = await (db.select(db.transactions)
            ..where((t) => t.id.equals('tx-paid')))
          .getSingle();
      expect(local.isPaid, isTrue);
    });
  });
}
