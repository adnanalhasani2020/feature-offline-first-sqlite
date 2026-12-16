import 'dart:async';
import 'dart:convert';
import 'dart:io';

class BusEvent {
  final bool refresh;
  final int? channel, member, partner;
  final bool? typing;
  const BusEvent({this.refresh = false, this.channel, this.member, this.partner, this.typing});
}

List<BusEvent> parseBusEvents(Object? raw) {
  if (raw is! List) return [];
  final events = <BusEvent>[];
  for (final item in raw) {
    if (item is! Map) continue;
    if (item['internal'] == true) {
      if (item['type'] == 'bus/subscription_outdated' || item['type'] == 'bus/last_id_reset') {
        events.add(const BusEvent(refresh: true));
      }
      continue;
    }
    final msg = item['message'];
    if (msg is! Map || msg['type'] is! String) continue;
    final type = msg['type'] as String;
    final payload = msg['payload'];
    if (type == 'mail.record/insert' && payload is Map) {
      if (payload.containsKey('mail.message') || payload.containsKey('discuss.channel')) {
        events.add(const BusEvent(refresh: true));
      }
      final members = payload['discuss.channel.member'];
      if (members is List) {
        for (final row in members) {
          if (row is! Map) continue;
          if (row['isTyping'] is bool && row['channel_id'] is int &&
              row['id'] is int && row['partner_id'] is int) {
            events.add(BusEvent(channel: row['channel_id'] as int,
              member: row['id'] as int, partner: row['partner_id'] as int,
              typing: row['isTyping'] as bool));
          } else {
            events.add(const BusEvent(refresh: true));
          }
        }
      }
    } else if (type.startsWith('discuss.channel/') || type.startsWith('mail.message/')) {
      events.add(const BusEvent(refresh: true));
    }
  }
  return events;
}

/// Foreground-only invalidation transport. Never renders a message from a bus packet.
class OdooBus {
  final Uri origin;
  final String version;
  final String? Function() session;
  final StreamController<BusEvent> _events = StreamController.broadcast();
  final StreamController<bool> _status = StreamController.broadcast();
  WebSocket? _socket;
  Timer? _retry, _presence;
  bool _active = false, _disposed = false, _connecting = false;
  int _generation = 0, _attempt = 0;
  int last;
  bool connected = false;
  final Set<int> _seen = {};
  OdooBus(this.origin, this.version, this.last, this.session);
  Stream<BusEvent> get events => _events.stream;
  Stream<bool> get status => _status.stream;
  void _setStatus(bool value) {
    if (_disposed || connected == value) return;
    connected = value;
    _status.add(value);
  }
  void start() {
    if (_disposed || _active) return;
    _active = true;
    _connect();
  }
  void _schedule() {
    if (!_active || _disposed || _retry?.isActive == true) return;
    final seconds = [2, 4, 8, 16, 30][_attempt.clamp(0, 4)];
    _attempt++;
    _retry = Timer(Duration(seconds: seconds), _connect);
  }
  Future<void> _connect() async {
    if (!_active || _disposed || _connecting || _socket != null) return;
    final token = session();
    if (token == null) return;
    _connecting = true;
    final generation = _generation;
    try {
      final url = origin.replace(scheme: origin.scheme == 'https' ? 'wss' : 'ws',
        path: '/websocket', queryParameters: {'version': version});
      final socket = await WebSocket.connect(url.toString(), headers: {
        HttpHeaders.cookieHeader: 'session_id=' + token,
        'Origin': origin.toString(),
      }).timeout(const Duration(seconds: 12), onTimeout: () {
        throw TimeoutException('Bus connection timeout');
      });
      if (!_active || _disposed || generation != _generation) {
        await socket.close(); return;
      }
      _socket = socket;
      socket.pingInterval = const Duration(seconds: 30);
      socket.listen((data) => _receive(socket, data), onDone: () => _lost(socket),
        onError: (Object _) => _lost(socket), cancelOnError: true);
      socket.add(jsonEncode({'event_name': 'subscribe',
        'data': {'channels': [], 'last': last, 'check_outdated': last > 0}}));
      _attempt = 0;
      _setStatus(true);
      _events.add(const BusEvent(refresh: true));
      _presence = Timer.periodic(const Duration(seconds: 55), (_) => _sendPresence());
      _sendPresence();
    } catch (_) {
      if (generation == _generation) {_setStatus(false); _schedule();}
    } finally {
      _connecting = false;
      if (_active && _socket == null) _schedule();
    }
  }
  void _sendPresence() {
    final socket = _socket;
    if (socket == null || !_active) return;
    try {
      socket.add(jsonEncode({'event_name': 'update_presence', 'data': {'inactivity_period': 0}}));
    } catch (_) {_lost(socket);}
  }
  void _receive(WebSocket socket, Object? data) {
    if (_socket != socket || !_active || _disposed || data is! String) return;
    try {
      final raw = jsonDecode(data);
      if (raw is! List) return;
      final fresh = [];
      for (final row in raw) {
        if (row is! Map) continue;
        if (row['internal'] == true) {
          if (row['type'] == 'bus/last_id_reset' && row['payload'] is int) {
            last = row['payload'] as int;
            _seen.clear();
          }
          fresh.add(row);
        } else if (row['id'] is int) {
          final id = row['id'] as int;
          if (!_seen.add(id)) continue;
          if (id > last) last = id;
          fresh.add(row);
        }
      }
      while (_seen.length > 512) {_seen.remove(_seen.first);}
      for (final event in parseBusEvents(fresh)) {_events.add(event);}
    } catch (_) {
      // Malformed/unsupported frames are not treated as data.
    }
  }
  void _lost(WebSocket socket) {
    if (_socket != socket) return;
    _socket = null;
    _presence?.cancel();
    _setStatus(false);
    unawaited(socket.close().then<void>((_) {}, onError: (Object _) {}));
    _schedule();
  }
  void pause() {
    _active = false;
    _generation++;
    _retry?.cancel();
    _presence?.cancel();
    final socket = _socket;
    _socket = null;
    _setStatus(false);
    if (socket != null) unawaited(socket.close().then<void>((_) {}, onError: (Object _) {}));
  }
  void dispose() {
    if (_disposed) return;
    pause();
    _disposed = true;
    unawaited(_events.close());
    unawaited(_status.close());
  }
}
