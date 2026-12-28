import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/sync/sync_events_client.dart';

class _FakeDioClient extends Mock implements DioClient {}

class _FakeStorage extends Mock implements FlutterSecureStorage {}

typedef _ResponseFactory = ResponseBody Function(RequestOptions options);

class _TestAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final List<StreamController<Uint8List>> streams = [];
  final Map<int, _ResponseFactory> _factories = {};

  void respondAt(int index, _ResponseFactory factory) {
    _factories[index] = factory;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final index = requests.length;
    requests.add(options);

    final factory = _factories[index];
    if (factory != null) {
      return factory(options);
    }

    final controller = StreamController<Uint8List>();
    streams.add(controller);
    var closed = false;
    void closeStream() {
      if (closed) return;
      closed = true;
      if (!controller.isClosed) {
        controller.close();
      }
    }

    cancelFuture?.then((_) => closeStream());
    options.cancelToken?.whenCancel.then((_) => closeStream());

    return ResponseBody(
      controller.stream,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Harness {
  _Harness({
    Duration watchdogTimeout = const Duration(milliseconds: 120),
    this.refreshResult = false,
  }) {
    adapter = _TestAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
      ..httpClientAdapter = adapter;
    dioClient = _FakeDioClient();
    storage = _FakeStorage();

    when(() => dioClient.dio).thenReturn(dio);
    when(() => dioClient.refreshAccessToken()).thenAnswer((_) async {
      refreshCalls++;
      return refreshResult;
    });
    when(() => storage.read(key: any(named: 'key')))
        .thenAnswer((invocation) async {
      final key = invocation.namedArguments[#key] as String?;
      if (key == StorageKeys.isGuestMode) return 'false';
      if (key == StorageKeys.accessToken) return 'access-token';
      return null;
    });

    client = SyncEventsClient(
      dioClient: dioClient,
      storage: storage,
      watchdogTimeout: watchdogTimeout,
    );
  }

  final bool refreshResult;
  late final _TestAdapter adapter;
  late final Dio dio;
  late final _FakeDioClient dioClient;
  late final _FakeStorage storage;
  late final SyncEventsClient client;
  int refreshCalls = 0;
}

Future<void> _waitUntil(
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 4),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!predicate()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timeout waiting for condition');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void _emit(_Harness harness, int streamIndex, String text) {
  harness.adapter.streams[streamIndex]
      .add(Uint8List.fromList(utf8.encode(text)));
}

void main() {
  group('SseFrameParser', () {
    test('interpreta eventos connected e data_changed corretamente', () {
      final parser = SseFrameParser();
      final events = parser.addChunk(
        'event: connected\n'
        'data: {"serverTime":"2026-12-12T12:00:00.000Z"}\n\n'
        ': ping\n\n'
        'event: data_changed\n'
        'data: {"entity":"transaction","source":"mcp","serverTime":"2026-12-12T12:00:05.000Z"}\n\n',
      );

      expect(events, hasLength(2));
      expect(events[0].isConnected, isTrue);
      expect(events[0].serverTime, '2026-12-12T12:00:00.000Z');

      expect(events[1].isDataChanged, isTrue);
      expect(events[1].entity, 'transaction');
      expect(events[1].source, 'mcp');
      expect(events[1].serverTime, '2026-12-12T12:00:05.000Z');
    });

    test('reconstroi frames fragmentados em multiplos chunks', () {
      final parser = SseFrameParser();
      expect(parser.addChunk('event: data_'), isEmpty);
      expect(parser.addChunk('changed\r\ndata: {"entity":'), isEmpty);

      final events =
          parser.addChunk('"credit_card","source":"mcp"}\r\n\r\n');
      expect(events, hasLength(1));
      expect(events.first.isDataChanged, isTrue);
      expect(events.first.entity, 'credit_card');
      expect(events.first.source, 'mcp');
    });

    test('ignora comentarios e linhas vazias sem data', () {
      final parser = SseFrameParser();
      final events = parser.addChunk(': ping\n\n: keepalive\n\n\n');
      expect(events, isEmpty);
    });
  });

  group('SyncEventsClient', () {
    test('isHealthy reflete atividade e watchdog derruba stream silencioso',
        () async {
      final harness = _Harness(watchdogTimeout: const Duration(milliseconds: 120));
      addTearDown(harness.client.dispose);

      expect(harness.client.isHealthy, isFalse);
      harness.client.start();

      await _waitUntil(() => harness.adapter.requests.length == 1);
      await _waitUntil(() => harness.adapter.streams.isNotEmpty &&
          harness.adapter.streams.first.hasListener);

      _emit(harness, 0, ': ping\n\n');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(harness.client.isHealthy, isTrue);

      // Sem novos chunks, o watchdog cancela o stream silencioso.
      await _waitUntil(() => harness.adapter.streams.first.isClosed,
          timeout: const Duration(seconds: 2));
      expect(harness.adapter.requests.first.cancelToken?.isCancelled, isTrue);

      // E a reconexão automática abre uma nova conexão.
      await _waitUntil(() => harness.adapter.requests.length >= 2,
          timeout: const Duration(seconds: 5));
      expect(harness.client.isActive, isTrue);
    });

    test('reconnect forca fechamento da conexao ativa e abre uma nova',
        () async {
      final harness = _Harness();
      addTearDown(harness.client.dispose);

      harness.client.start();
      await _waitUntil(() => harness.adapter.requests.length == 1);
      await _waitUntil(() => harness.adapter.streams.isNotEmpty &&
          harness.adapter.streams.first.hasListener);

      _emit(harness, 0, ': ping\n\n');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(harness.client.isHealthy, isTrue);

      final firstToken = harness.adapter.requests.first.cancelToken!;
      harness.client.reconnect();

      expect(firstToken.isCancelled, isTrue);
      expect(harness.client.isActive, isTrue);
      expect(harness.client.isHealthy, isFalse);

      await _waitUntil(() => harness.adapter.requests.length >= 2);
      expect(
        harness.adapter.requests[1].cancelToken,
        isNot(same(firstToken)),
      );
    });

    test('ao receber 401 renovacao do token reconecta mantendo sessao ativa',
        () async {
      final harness = _Harness(refreshResult: true);
      harness.adapter.respondAt(
        0,
        (_) => ResponseBody.fromString(
          '{"message":"unauthorized"}',
          401,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      addTearDown(harness.client.dispose);

      harness.client.start();

      await _waitUntil(() => harness.refreshCalls == 1);
      expect(harness.client.isActive, isTrue);

      await _waitUntil(() => harness.adapter.requests.length >= 2,
          timeout: const Duration(seconds: 3));
      expect(harness.adapter.requests[0].path, ApiEndpoints.syncEvents);
      expect(harness.adapter.requests[1].path, ApiEndpoints.syncEvents);
      expect(harness.client.isActive, isTrue);

      await _waitUntil(() => harness.adapter.streams.isNotEmpty &&
          harness.adapter.streams.first.hasListener);
      _emit(harness, 0, ': ping\n\n');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(harness.client.isHealthy, isTrue);
    });
  });
}
