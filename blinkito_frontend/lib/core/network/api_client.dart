import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../constants/api_constants.dart';
import '../storage/local_storage.dart';

/// Error with a user-friendly message pulled from FastAPI's `detail`.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode, this.data});

  final String message;
  final int? statusCode;
  final dynamic data;

  bool get isUnauthorized => statusCode == 401;
  bool get isConflict => statusCode == 409;

  @override
  String toString() => message;

  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    if (response == null) {
      final offline = e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout;
      return ApiException(
        offline
            ? 'Cannot reach the server. Check your connection and that the backend is running.'
            : 'Something went wrong. Please try again.',
      );
    }
    return ApiException(
      _messageFrom(response.data) ?? 'Request failed (${response.statusCode})',
      statusCode: response.statusCode,
      data: response.data,
    );
  }

  /// FastAPI sends: {"detail": "text"} | {"detail": [{"msg": ...}]} | {"detail": {"message": ...}}
  static String? _messageFrom(dynamic data) {
    if (data is! Map) return null;
    final detail = data['detail'];
    if (detail is String) return detail;
    if (detail is Map && detail['message'] is String) return detail['message'] as String;
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map && first['msg'] != null) {
        final msg = first['msg'].toString().replaceFirst('Value error, ', '');
        final loc = first['loc'];
        final field = (loc is List && loc.isNotEmpty) ? loc.last.toString() : null;
        return field != null && field != 'body' ? '$field: $msg' : msg;
      }
    }
    return null;
  }
}

/// Thin Dio wrapper: base URL, JWT header, error mapping, 401 callback.
class ApiClient {
  ApiClient(this._storage) {
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.baseUrl,
        connectTimeout: ApiConstants.connectTimeout,
        receiveTimeout: ApiConstants.receiveTimeout,
        contentType: Headers.jsonContentType,
        responseType: ResponseType.json,
      ),
    );
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = _storage.token;
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401 && _storage.token != null) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
    if (kDebugMode) {
      _dio.interceptors.add(LogInterceptor(requestBody: true, responseBody: false, logPrint: _log));
    }
  }

  final LocalStorage _storage;
  late final Dio _dio;

  /// Set by AuthProvider: logs the user out when the token is rejected.
  VoidCallback? onUnauthorized;

  String? get token => _storage.token;

  static void _log(Object o) => debugPrint('[API] $o');

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get(path, queryParameters: _clean(query)));

  Future<dynamic> post(String path, {Object? data, Map<String, dynamic>? query}) =>
      _send(() => _dio.post(path, data: data, queryParameters: _clean(query)));

  Future<dynamic> put(String path, {Object? data}) => _send(() => _dio.put(path, data: data));

  Future<dynamic> patch(String path, {Object? data}) => _send(() => _dio.patch(path, data: data));

  Future<dynamic> delete(String path) => _send(() => _dio.delete(path));

  Future<dynamic> _send(Future<Response> Function() request) async {
    try {
      final response = await request();
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  /// Drops null query values so FastAPI doesn't receive "null" strings.
  Map<String, dynamic>? _clean(Map<String, dynamic>? query) {
    if (query == null) return null;
    return Map.of(query)..removeWhere((_, v) => v == null || (v is String && v.isEmpty));
  }
}
