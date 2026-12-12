import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:kuanto_app/core/api/dio_client.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/storage/secure_storage_config.dart';

/// Evento remoto recebido via SSE (`GET /api/sync/events`).
@immutable
class SyncRemoteEvent {
  const SyncRemoteEvent({
    required this.event,
    this.entity,
    this.source,
    this.serverTime,
  });

  final String event;
  final String? entity;
  final String? source;
  final String? serverTime;

  bool get isDataChanged => event == 'data_changed';
  bool get isConnected => event == 'connected';
}

/// Parser incremental de frames SSE (`event:`, `data:`, comentários `:`).
class SseFrameParser {
  final StringBuffer _lineBuffer = StringBuffer();
  String _currentEvent = 'message';
  final List<String> _dataLines = <String>[];

  /// Processa um chunk UTF-8 e devolve os eventos completos encontrados.
  List<SyncRemoteEvent> addChunk(String chunk) {
    final emitted = <SyncRemoteEvent>[];
    for (var i = 0; i < chunk.length; i++) {
      final char = chunk[i];
      if (char == '\r') {
        continue;
      }
      if (char == '\n') {
        final line = _lineBuffer.toString();
        _lineBuffer.clear();
        final event = _processLine(line);
        if (event != null) {
          emitted.add(event);
        }
      } else {
        _lineBuffer.write(char);
      }
    }
    return emitted;
  }

  SyncRemoteEvent? _processLine(String line) {
    if (line.isEmpty) {
      if (_dataLines.isEmpty) {
        _currentEvent = 'message';
        return null;
      }
      final rawData = _dataLines.join('\n');
      final eventName = _currentEvent;
      _dataLines.clear();
      _currentEvent = 'message';

      Map<String, dynamic>? decoded;
      try {
        final parsed = json.decode(rawData);
        if (parsed is Map) {
          decoded = Map<String, dynamic>.from(parsed);
        }
      } catch (_) {}

      return SyncRemoteEvent(
        event: eventName,
        entity: decoded?['entity']?.toString(),
        source: decoded?['source']?.toString(),
        serverTime: decoded?['serverTime']?.toString(),
      );
    }

    // Comentário / heartbeat (`: ping`).
    if (line.startsWith(':')) return null;

    final sep = line.indexOf(':');
    final field = sep == -1 ? line : line.substring(0, sep);
    var value = sep == -1 ? '' : line.substring(sep + 1);
    if (value.startsWith(' ')) {
      value = value.substring(1);
    }

    if (field == 'event') {
      _currentEvent = value.isEmpty ? 'message' : value;
    } else if (field == 'data') {
      _dataLines.add(value);
    }
    return null;
  }

  void reset() {
    _lineBuffer.clear();
    _dataLines.clear();
    _currentEvent = 'message';
  }
}

/// Cliente SSE leve para escutar eventos do servidor enquanto o app está aberto.
///
/// Reaproveita o [DioClient] (JWT + refresh token automático) e aplica
/// backoff exponencial em quedas de rede. Deve ser pausado em background
/// via [stop] e retomado em foreground via [start].
class SyncEventsClient {
  SyncEventsClient({
    DioClient? dioClient,
    FlutterSecureStorage? storage,
  })  : _dioClient = dioClient ?? DioClient(),
        _storage = storage ?? SecureStorageConfig.create();

  final DioClient _dioClient;
  final FlutterSecureStorage _storage;

  final StreamController<SyncRemoteEvent> _eventsController =
      StreamController<SyncRemoteEvent>.broadcast();

  static const List<int> _backoffSeconds = [2, 4, 8, 16, 30];

  bool _active = false;
  bool _disposed = false;
  bool _connecting = false;
  int _attempt = 0;
  CancelToken? _cancelToken;
  Timer? _reconnectTimer;

  Stream<SyncRemoteEvent> get events => _eventsController.stream;

  bool get isActive => _active;

  void start() {
    if (_disposed || _active) return;
    _active = true;
    _attempt = 0;
    unawaited(_connect());
  }

  void stop() {
    _active = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cancelToken?.cancel('stopped');
    _cancelToken = null;
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    stop();
    unawaited(_eventsController.close());
  }

  Future<bool> _hasValidSession() async {
    try {
      final isGuest = await _storage.read(key: StorageKeys.isGuestMode);
      if (isGuest == 'true') return false;
      final token = await _storage.read(key: StorageKeys.accessToken);
      if (token == null || token.isEmpty || token.startsWith('guest_token_')) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _connect() async {
    if (!_active || _disposed || _connecting) return;
    _connecting = true;

    try {
      if (!await _hasValidSession()) {
        _active = false;
        return;
      }

      final cancelToken = CancelToken();
      _cancelToken = cancelToken;

      final response = await _dioClient.dio.get<ResponseBody>(
        ApiEndpoints.syncEvents,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: Duration.zero,
          headers: const {
            'Accept': 'text/event-stream',
            'Cache-Control': 'no-cache',
          },
        ),
      );

      final body = response.data;
      if (body == null) {
        _scheduleReconnect();
        return;
      }

      final parser = SseFrameParser();
      await for (final chunk in body.stream.cast<List<int>>().transform(utf8.decoder)) {
        if (!_active || _disposed) break;
        final parsedEvents = parser.addChunk(chunk);
        for (final ev in parsedEvents) {
          if (ev.isConnected) {
            _attempt = 0;
          } else if (ev.isDataChanged && !_eventsController.isClosed) {
            _eventsController.add(ev);
          }
        }
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return;
      }
      // Se 401 mesmo após tentativa de refresh do interceptor, pausa SSE.
      if (e.response?.statusCode == 401) {
        _active = false;
        return;
      }
    } catch (_) {
      // Queda de rede ou socket fechado: tenta reconectar com backoff.
    } finally {
      _connecting = false;
      _cancelToken = null;
      if (_active && !_disposed) {
        _scheduleReconnect();
      }
    }
  }

  void _scheduleReconnect() {
    if (!_active || _disposed) return;
    _reconnectTimer?.cancel();
    final delaySec =
        _backoffSeconds[_attempt.clamp(0, _backoffSeconds.length - 1)];
    if (_attempt < _backoffSeconds.length - 1) {
      _attempt++;
    }
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (_active && !_disposed) {
        unawaited(_connect());
      }
    });
  }
}
