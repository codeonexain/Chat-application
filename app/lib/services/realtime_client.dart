import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/config.dart';

typedef TicketFn = Future<String> Function();
typedef EventHandler = void Function(String type, Map<String, dynamic> payload);

class RealtimeClient {
  RealtimeClient({required this.getTicket, this.onEvent});

  final TicketFn getTicket;
  EventHandler? onEvent;

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _ping;
  Timer? _reconnect;
  bool _wanted = false;
  int _attempt = 0;

  bool get connected => _channel != null && _wanted;

  Future<void> connect() async {
    _wanted = true;
    _attempt = 0;
    await _open();
  }

  Duration _backoff() {
    // Exponential backoff with jitter: 1s, 2s, 4s … capped at 30s.
    final exp = _attempt.clamp(0, 5);
    final baseMs = (1000 * (1 << exp)).clamp(1000, 30000);
    final jitter = DateTime.now().millisecond % 400;
    return Duration(milliseconds: baseMs + jitter);
  }

  void _scheduleReconnect() {
    if (!_wanted) return;
    _reconnect?.cancel();
    final delay = _backoff();
    _attempt++;
    _reconnect = Timer(delay, _open);
  }

  Future<void> _open() async {
    await disconnect(keepWanted: true);
    if (!_wanted) return;
    try {
      final ticket = await getTicket();
      final uri = Uri.parse('${AppConfig.wsBase}/v1/ws?ticket=$ticket');
      _channel = WebSocketChannel.connect(uri);
      _attempt = 0;
      _sub = _channel!.stream.listen(
        (data) {
          try {
            final map = jsonDecode(data as String) as Map<String, dynamic>;
            final type = map['type'] as String? ?? '';
            final payload = map['payload'];
            Map<String, dynamic> body = {};
            if (payload is Map<String, dynamic>) {
              body = payload;
            } else if (payload is String && payload.isNotEmpty) {
              final decoded = jsonDecode(payload);
              if (decoded is Map<String, dynamic>) body = decoded;
            }
            onEvent?.call(type, body);
          } catch (_) {}
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
      );
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) {
        send('presence.ping', {});
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void send(String type, Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null) return;
    ch.sink.add(jsonEncode({'type': type, 'payload': payload}));
  }

  Future<void> disconnect({bool keepWanted = false}) async {
    if (!keepWanted) {
      _wanted = false;
      _reconnect?.cancel();
      _reconnect = null;
      _attempt = 0;
    }
    _ping?.cancel();
    _ping = null;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
  }
}
