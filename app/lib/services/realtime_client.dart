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
  bool _wanted = false;

  bool get connected => _channel != null && _wanted;

  Future<void> connect() async {
    _wanted = true;
    await _open();
  }

  Future<void> _open() async {
    await disconnect(keepWanted: true);
    if (!_wanted) return;
    try {
      final ticket = await getTicket();
      final uri = Uri.parse('${AppConfig.wsBase}/v1/ws?ticket=$ticket');
      _channel = WebSocketChannel.connect(uri);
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
        onDone: () {
          if (_wanted) {
            Future<void>.delayed(const Duration(seconds: 2), _open);
          }
        },
        onError: (_) {
          if (_wanted) {
            Future<void>.delayed(const Duration(seconds: 2), _open);
          }
        },
      );
      _ping?.cancel();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) {
        send('presence.ping', {});
      });
    } catch (_) {
      if (_wanted) {
        Future<void>.delayed(const Duration(seconds: 3), _open);
      }
    }
  }

  void send(String type, Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null) return;
    ch.sink.add(jsonEncode({'type': type, 'payload': payload}));
  }

  Future<void> disconnect({bool keepWanted = false}) async {
    if (!keepWanted) _wanted = false;
    _ping?.cancel();
    _ping = null;
    await _sub?.cancel();
    _sub = null;
    await _channel?.sink.close();
    _channel = null;
  }
}
