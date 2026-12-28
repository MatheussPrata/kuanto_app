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
    this.watchdogTimeout = const Duration(seconds: 45),
  })  : _dioClient = dioClient ?? DioClient(),
        _storage = storage ?? SecureStorageConfig.create();

  final DioClient _dioClient;
  final FlutterSecureStorage _storage;
  final Duration watchdogTimeout;

  final StreamController<SyncRemoteEvent> _eventsController =
      StreamController<SyncRemoteEvent>.broadcast();

  static const List<int> _backoffSeconds = [2, 4, 8, 16, 30];

  bool _active = false;
  bool _disposed = false;
  bool _connecting = false;
  int _attempt = 0;
  int _generation = 0;
  DateTime? _lastActivityAt;
  CancelToken? _cancelToken;
  Timer? _reconnectTimer;
  Timer? _watchdogTimer;

  Stream<SyncRemoteEvent> get events => _eventsController.stream;

  bool get isActive => _active;

  bool get isHealthy =>
      _active &&
      _lastActivityAt != null &&
      DateTime.now().difference(_lastActivityAt!) <
          watchdogTimeout + const Duration(seconds: 10);

  void start() {
    if (_disposed || _active) return;
    _active = true;
    _attempt = 0;
    unawaited(_connect());
  }

  void stop() {
    _generation++;
    _active = false;
    _connecting = false;
    _lastActivityAt = null;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cancelToken?.cancel('stopped');
    _cancelToken = null;
  }

  void reconnect() {
    if (_disposed) return;
    _generation++;
    _watchdogTimer?.cancel();
    _watchdogTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cancelToken?.cancel('SSE reconnect');
    _cancelToken = null;
    _connecting = false;
    _active = true;
    _attempt = 0;
    _lastActivityAt = null;
    unawaited(_connect());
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

  void _touchActivity() {
    _lastActivityAt = DateTime.now();
    _watchdogTimer?.cancel();
    final generation = _generation;
    _watchdogTimer = Timer(watchdogTimeout, () {
      if (generation != _generation || !_active || _disposed) return;
      _cancelToken?.cancel('SSE watchdog timeout');
    });
  }

  Future<void> _connect() async {
    if (!_active || _disposed || _connecting) return;
    final generation = _generation;
    _connecting = true;
    CancelToken? cancelToken;
    Duration? reconnectDelay;

    try {
      if (!await _hasValidSession()) {
        if (generation == _generation) {
          _active = false;
        }
        return;
      }
      if (generation != _generation || !_active || _disposed) return;

      final token = CancelToken();
      cancelToken = token;
      _cancelToken = token;

      final response = await _dioClient.dio.get<ResponseBody>(
        ApiEndpoints.syncEvents,
        cancelToken: token,
        options: Options(
          responseType: ResponseType.stream,
          receiveTimeout: Duration.zero,
          headers: const {
            'Accept': 'text/event-stream',
            'Cache-Control': 'no-cache',
          },
        ),
      );

      if (generation != _generation || !_active || _disposed) return;

      final body = response.data;
      if (body == null) {
        return;
      }

      _touchActivity();
      final parser = SseFrameParser();
      await for (final chunk in body.stream.cast<List<int>>().transform(utf8.decoder)) {
        if (generation != _generation || !_active || _disposed) break;
        _touchActivity();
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
      if (generation != _generation || !_active || _disposed) return;
      if (CancelToken.isCancel(e)) return;
      // 401: tenta renovar o access token antes de desistir da sessão.
      if (e.response?.statusCode == 401) {
        final refreshed = await _dioClient.refreshAccessToken();
        if (generation != _generation || !_active || _disposed) return;
        if (refreshed) {
          _attempt = 0;
          reconnectDelay = const Duration(seconds: 1);
          return;
        }
        // Só encerra a sessão se não houver mais token salvo no storage.
        final hasSession = await _hasValidSession();
        if (generation != _generation || !_active || _disposed) return;
        if (!hasSession) {
          _active = false;
          return;
        }
        // Falha transitória no refresh: continua tentando com backoff.
      }
    } catch (_) {
      // Queda de rede ou socket fechado: tenta reconectar com backoff.
    } finally {
      if (generation == _generation) {
        _connecting = false;
        if (identical(_cancelToken, cancelToken)) {
          _cancelToken = null;
        }
        _watchdogTimer?.cancel();
        _watchdogTimer = null;
        if (_active && !_disposed) {
          _scheduleReconnect(delay: reconnectDelay);
        }
      }
    }
  }

  void _scheduleReconnect({Duration? delay}) {
    if (!_active || _disposed) return;
    _reconnectTimer?.cancel();
    final Duration reconnectDelay;
    if (delay != null) {
      reconnectDelay = delay;
    } else {
      final delaySec =
          _backoffSeconds[_attempt.clamp(0, _backoffSeconds.length - 1)];
      if (_attempt < _backoffSeconds.length - 1) {
        _attempt++;
      }
      reconnectDelay = Duration(seconds: delaySec);
    }
    _reconnectTimer = Timer(reconnectDelay, () {
      if (_active && !_disposed) {
        unawaited(_connect());
      }
    });
  }
}
