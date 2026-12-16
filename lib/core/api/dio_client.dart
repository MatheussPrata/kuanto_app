import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:kuanto_app/core/api/endpoints.dart';
import 'package:kuanto_app/core/storage/secure_storage_config.dart';

class DioClient {
  static final DioClient _instance = DioClient._internal();
  factory DioClient() => _instance;
  DioClient._internal();

  late final Dio dio;
  late final FlutterSecureStorage _storage;
  late final Connectivity _connectivity;
  Future<_RefreshOutcome>? _refreshFuture;

  void init({String baseUrl = 'https://pratadev.duckdns.org/api'}) {
    _storage = SecureStorageConfig.create();
    _connectivity = Connectivity();

    dio = Dio(BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
      sendTimeout: const Duration(seconds: 20),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    ));

    // Validação TLS padrão do sistema (sem bypass de certificado).
    // Nenhum badCertificateCallback é configurado; a validação real do
    // certificado é mantida para evitar MITM.
    dio.interceptors.addAll([
      _AuthInterceptor(this),
      if (kDebugMode) _LoggingInterceptor(),
      _ErrorInterceptor(),
    ]);
  }

  // Helper to check connectivity
  Future<bool> isConnected() async {
    final result = await _connectivity.checkConnectivity();
    return result.isNotEmpty && result.first != ConnectivityResult.none;
  }

  // Refresh the access token using the stored refresh token (sent no corpo
  // JSON, conforme o backend). Atualiza ambos os tokens em caso de sucesso.
  // Single-flight: chamadas concorrentes reaproveitam o mesmo refresh para
  // evitar rotacionar o token duas vezes e derrubar a sessão.
  Future<bool> refreshToken() => refreshAccessToken();

  Future<bool> refreshAccessToken() async {
    final outcome = await _refreshWithOutcome();
    return outcome == _RefreshOutcome.success;
  }

  Future<_RefreshOutcome> _refreshWithOutcome() {
    return _refreshFuture ??= _performRefresh().whenComplete(() {
      _refreshFuture = null;
    });
  }

  Future<_RefreshOutcome> _performRefresh() async {
    try {
      final refreshToken = await _storage.read(key: StorageKeys.refreshToken);
      // Skip refresh for guest tokens (local-only)
      if (refreshToken == null ||
          refreshToken.isEmpty ||
          refreshToken.startsWith('guest_refresh_')) {
        return _RefreshOutcome.failed;
      }

      final response = await dio.post(
        ApiEndpoints.authRefresh,
        data: {'refreshToken': refreshToken},
      );

      final statusCode = response.statusCode;
      if (statusCode == 200) {
        final data = response.data?['data'];
        if (data is Map<String, dynamic>) {
          final accessToken = data['accessToken'] as String?;
          final newRefreshToken = data['refreshToken'] as String?;
          if (accessToken != null && accessToken.isNotEmpty) {
            await _storage.write(
                key: StorageKeys.accessToken, value: accessToken);
            if (newRefreshToken != null && newRefreshToken.isNotEmpty) {
              await _storage.write(
                  key: StorageKeys.refreshToken, value: newRefreshToken);
            }
            return _RefreshOutcome.success;
          }
        }
      }
      if (statusCode == 401 || statusCode == 403) {
        return _RefreshOutcome.rejected;
      }
    } on DioException catch (e) {
      final statusCode = e.response?.statusCode;
      if (statusCode == 401 || statusCode == 403) {
        return _RefreshOutcome.rejected;
      }
      return _RefreshOutcome.failed;
    } catch (_) {
      return _RefreshOutcome.failed;
    }
    return _RefreshOutcome.failed;
  }
}

enum _RefreshOutcome { success, rejected, failed }

class _AuthInterceptor extends Interceptor {
  final DioClient _client;
  _AuthInterceptor(this._client);

  static const _publicPaths = [
    '/health',
    '/ready',
    '/live',
    '/auth/login',
    '/auth/register',
    '/auth/refresh',
    '/auth/forgot-password',
    '/auth/reset-password',
  ];

  @override
  void onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final isPublic = _publicPaths.any((path) => options.path.contains(path));
    if (!isPublic) {
      final accessToken =
          await _client._storage.read(key: StorageKeys.accessToken);
      // Skip adding Authorization header for guest tokens (local-only)
      if (accessToken != null &&
          accessToken.isNotEmpty &&
          !accessToken.startsWith('guest_token_')) {
        options.headers['Authorization'] = 'Bearer $accessToken';
      }
    }
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    if (err.response?.statusCode == 401 &&
        !err.requestOptions.path.contains('/auth/refresh')) {
      final accessToken =
          await _client._storage.read(key: StorageKeys.accessToken);
      final isGuest =
          accessToken != null && accessToken.startsWith('guest_token_');
      if (isGuest) {
        // Guest mode is local-only. Never wipe the local session because a
        // protected endpoint rejected an anonymous request.
        handler.next(err);
        return;
      }
      final outcome = await _client._refreshWithOutcome();
      if (outcome == _RefreshOutcome.success) {
        final newAccessToken =
            await _client._storage.read(key: StorageKeys.accessToken);
        err.requestOptions.headers['Authorization'] = 'Bearer $newAccessToken';
        try {
          err.requestOptions.extra['_retried'] = true;
          final response = await _client.dio.fetch(err.requestOptions);
          handler.resolve(response);
          return;
        } catch (e) {
          handler.next(err);
          return;
        }
      }
      // Only wipe session if refresh token was explicitly rejected (401/403)
      // from /auth/refresh. Network/timeout/5xx errors keep session intact.
      if (outcome == _RefreshOutcome.rejected) {
        await _client._storage.deleteAll();
      }
    }
    handler.next(err);
  }
}

class _LoggingInterceptor extends Interceptor {
  static const _sensitiveEndpoints = [
    '/auth/login',
    '/auth/register',
    '/auth/refresh',
    '/auth/forgot-password',
    '/auth/reset-password',
  ];

  bool _isSensitive(String path) =>
      _sensitiveEndpoints.any((endpoint) => path.contains(endpoint));

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    debugPrint('🌐 REQUEST: ${options.method} ${options.path}');
    if (options.data != null) {
      if (_isSensitive(options.path)) {
        debugPrint('📤 BODY: [REDACTED]');
      } else {
        debugPrint('📤 BODY: ${options.data}');
      }
    }
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    debugPrint(
        '✅ RESPONSE: ${response.statusCode} ${response.requestOptions.path}');
    if (response.data != null && _isSensitive(response.requestOptions.path)) {
      debugPrint('📥 RESPONSE: [REDACTED]');
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint(
        '❌ ERROR: ${err.response?.statusCode} ${err.requestOptions.path}');
    if (err.response?.data != null) {
      if (_isSensitive(err.requestOptions.path)) {
        debugPrint('📥 ERROR BODY: [REDACTED]');
      } else {
        debugPrint('📥 ERROR BODY: ${err.response?.data}');
      }
    }
    handler.next(err);
  }
}

class _ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // Transform DioException into AppException
    String message;
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        message = 'Tempo de conexão esgotado. Verifique sua internet.';
        break;
      case DioExceptionType.badResponse:
        final data = err.response?.data;
        if (data is Map && data['message'] != null) {
          message = data['message'].toString();
        } else {
          message = 'Erro do servidor: ${err.response?.statusCode}';
        }
        break;
      case DioExceptionType.cancel:
        message = 'Requisição cancelada';
        break;
      case DioExceptionType.connectionError:
        // Check if it's an SSL handshake error
        if (err.error is HandshakeException) {
          message =
              'Erro de certificado SSL. Verifique se o certificado do servidor é válido.';
        } else {
          message = 'Sem conexão com o servidor. Verifique sua internet.';
        }
        break;
      default:
        message = 'Erro inesperado: ${err.message}';
    }
    err = DioException(
      requestOptions: err.requestOptions,
      error: message,
      type: err.type,
      response: err.response,
    );
    handler.next(err);
  }
}

// Exception classes for cleaner error handling
class AppException implements Exception {
  final String message;
  final int? statusCode;
  AppException(this.message, {this.statusCode});
  @override
  String toString() => message;
}

class AuthException extends AppException {
  AuthException(String message) : super(message, statusCode: 401);
}

class NetworkException extends AppException {
  NetworkException(String message) : super(message, statusCode: 0);
}

class ServerException extends AppException {
  ServerException(String message) : super(message, statusCode: 500);
}