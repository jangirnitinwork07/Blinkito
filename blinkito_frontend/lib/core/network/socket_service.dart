import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../constants/api_constants.dart';

typedef SocketEventHandler = void Function(String event, Map<String, dynamic> data);

/// Auto-reconnecting WebSocket used for live order tracking and the admin order feed.
/// Messages from the backend look like: {"event": "order_updated", "data": {...}}
class LiveSocket {
  LiveSocket({required this.path, required this.token, required this.onEvent});

  final String path; // e.g. "/orders/12/ws" or "/admin/ws"
  final String token;
  final SocketEventHandler onEvent;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _pingTimer;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _closed = false;

  /// Notifies listeners when the connection goes up / down.
  final ValueNotifier<bool> connected = ValueNotifier(false);

  void connect() {
    _closed = false;
    _open();
  }

  void _open() {
    if (_closed) return;
    final uri = Uri.parse('${ApiConstants.wsBaseUrl}$path')
        .replace(queryParameters: {'token': token});
    try {
      _channel = WebSocketChannel.connect(uri);
    } catch (e) {
      debugPrint('[WS] connect failed: $e');
      _scheduleRetry();
      return;
    }
    // Connection failures also arrive on the stream; this just silences the duplicate.
    _channel!.ready.catchError((Object _) {});
    _sub = _channel!.stream.listen(
      _handleMessage,
      onError: (Object e) {
        debugPrint('[WS] error: $e');
        _onDown();
      },
      onDone: _onDown,
      cancelOnError: true,
    );
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      try {
        _channel?.sink.add('ping');
      } catch (_) {}
    });
  }

  void _handleMessage(dynamic raw) {
    if (!connected.value) connected.value = true;
    _attempt = 0;
    try {
      final msg = jsonDecode(raw as String) as Map<String, dynamic>;
      final event = msg['event'] as String? ?? '';
      if (event == 'pong') return;
      final data = msg['data'];
      onEvent(event, data is Map<String, dynamic> ? data : <String, dynamic>{});
    } catch (e) {
      debugPrint('[WS] bad message: $e');
    }
  }

  void _onDown() {
    connected.value = false;
    _pingTimer?.cancel();
    _sub?.cancel();
    _sub = null;
    // 4401 / 4403 / 4404 = auth or not-found: retrying will not help.
    final code = _channel?.closeCode;
    if (code != null && code >= 4400 && code < 4500) {
      _closed = true;
      return;
    }
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (_closed) return;
    _retryTimer?.cancel();
    final seconds = 1 << math.min(_attempt, 5); // 1,2,4,8,16,32 s
    _attempt++;
    _retryTimer = Timer(Duration(seconds: seconds), _open);
  }

  void close() {
    _closed = true;
    _retryTimer?.cancel();
    _pingTimer?.cancel();
    _sub?.cancel();
    _channel?.sink.close();
    _channel = null;
    connected.value = false;
  }

  void dispose() {
    close();
    connected.dispose();
  }
}
