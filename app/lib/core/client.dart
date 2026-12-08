// Client TCP/TLS du protocole Hémora.
//
// - une connexion persistante par appareil ;
// - trames préfixées par leur longueur (4 octets big-endian) ;
// - requêtes/réponses corrélées par identifiant ;
// - événements serveur diffusés sur un flux ;
// - battement de cœur et reconnexion automatique avec délai croissant.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'protocol.dart';

enum ClientState { disconnected, connecting, connected, reconnecting }

extension ClientStateLabel on ClientState {
  String get label {
    switch (this) {
      case ClientState.disconnected:
        return 'Hors ligne';
      case ClientState.connecting:
        return 'Connexion…';
      case ClientState.connected:
        return 'Connecté';
      case ClientState.reconnecting:
        return 'Reconnexion…';
    }
  }
}

class HemoraClient {
  HemoraClient({
    this.host = '127.0.0.1',
    this.port = 7070,
    this.tls = true,
    this.allowBadCertificate = true,
  });

  String host;
  int port;
  bool tls;

  /// En démonstration le serveur utilise un certificat auto-signé.
  /// En production, passer cette option à false.
  bool allowBadCertificate;

  static const Duration heartbeatInterval = Duration(seconds: 25);
  static const Duration requestTimeout = Duration(seconds: 20);

  /// Appelé après une reconnexion réussie (le client doit se ré-authentifier).
  Future<void> Function()? onReconnected;

  final StreamController<ServerEvent> _events =
      StreamController<ServerEvent>.broadcast();
  final StreamController<ClientState> _states =
      StreamController<ClientState>.broadcast();
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  final List<int> _buffer = <int>[];

  Socket? _socket;
  StreamSubscription<Uint8List>? _subscription;
  Timer? _heartbeat;
  Timer? _reconnectTimer;
  Future<void>? _connectFuture;
  int _generation = 0;
  int _sequence = 0;
  int _attempt = 0;
  bool _manualClose = false;
  bool _disposed = false;
  bool _hasConnectedOnce = false;
  ClientState _state = ClientState.disconnected;

  Stream<ServerEvent> get events => _events.stream;
  Stream<ClientState> get states => _states.stream;
  ClientState get state => _state;
  bool get isConnected => _socket != null;

  /// Ouvre la connexion. Sans effet si elle est déjà ouverte.
  Future<void> connect() {
    if (_socket != null) return Future<void>.value();
    final inFlight = _connectFuture;
    if (inFlight != null) return inFlight;
    final future = _connectOnce();
    _connectFuture = future;
    return future.whenComplete(() => _connectFuture = null);
  }

  Future<void> _connectOnce() async {
    _manualClose = false;
    _setState(
      _hasConnectedOnce ? ClientState.reconnecting : ClientState.connecting,
    );
    try {
      final Socket socket;
      if (tls) {
        socket = await SecureSocket.connect(
          host,
          port,
          timeout: const Duration(seconds: 8),
          onBadCertificate: allowBadCertificate
              ? (X509Certificate certificate) => true
              : null,
        );
      } else {
        socket = await Socket.connect(
          host,
          port,
          timeout: const Duration(seconds: 8),
        );
      }
      if (_disposed) {
        socket.destroy();
        return;
      }
      _generation++;
      final generation = _generation;
      _socket = socket;
      _buffer.clear();
      try {
        socket.setOption(SocketOption.tcpNoDelay, true);
      } catch (_) {
        // option non critique
      }
      _subscription = socket.listen(
        (Uint8List chunk) {
          if (generation == _generation) _onData(chunk);
        },
        onError: (Object error) {
          if (generation == _generation) _handleDisconnect(error);
        },
        onDone: () {
          if (generation == _generation) _handleDisconnect(null);
        },
        cancelOnError: false,
      );
      _hasConnectedOnce = true;
      _attempt = 0;
      _startHeartbeat();
      _setState(ClientState.connected);
    } catch (error) {
      _socket = null;
      _setState(ClientState.disconnected);
      rethrow;
    }
  }

  /// Envoie une requête et attend la réponse portant le même identifiant.
  Future<Map<String, dynamic>> request(
    String type, [
    Map<String, dynamic>? data,
  ]) {
    final socket = _socket;
    if (socket == null) {
      throw const HemoraException(
        'offline',
        'Connexion au serveur interrompue. Vérifiez que le serveur Hémora est démarré.',
      );
    }
    final id = 'cli-${++_sequence}';
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    try {
      socket.add(
        encodeFrame(<String, dynamic>{
          'v': protocolVersion,
          'id': id,
          'type': type,
          'data': ?data,
        }),
      );
    } catch (error) {
      _pending.remove(id);
      return Future<Map<String, dynamic>>.error(
        const HemoraException('offline', 'Impossible d’envoyer le message.'),
      );
    }
    return completer.future.timeout(
      requestTimeout,
      onTimeout: () {
        _pending.remove(id);
        throw const HemoraException(
          'timeout',
          'Le serveur ne répond pas. Vérifiez votre connexion puis réessayez.',
        );
      },
    );
  }

  void _onData(Uint8List chunk) {
    _buffer.addAll(chunk);
    while (_buffer.length >= 4) {
      final header = Uint8List.fromList(_buffer.sublist(0, 4));
      final length = ByteData.sublistView(header).getUint32(0, Endian.big);
      if (length <= 0 || length > maxFrameSize) {
        _handleDisconnect('Trame invalide');
        return;
      }
      if (_buffer.length < 4 + length) return;
      final payload = Uint8List.fromList(_buffer.sublist(4, 4 + length));
      _buffer.removeRange(0, 4 + length);
      try {
        _dispatch(decodeFrame(payload));
      } catch (_) {
        // Un message illisible ne doit jamais couper la session.
      }
    }
  }

  void _dispatch(Map<String, dynamic> envelope) {
    final event = envelope['event'];
    if (event is String && event.isNotEmpty) {
      _events.add(ServerEvent(event, asMap(envelope['data'])));
      return;
    }
    final id = envelope['id'];
    if (id is! String) return;
    final completer = _pending.remove(id);
    if (completer == null || completer.isCompleted) return;
    if (envelope['ok'] == false) {
      final error = asMap(envelope['error']);
      completer.completeError(
        HemoraException(
          error['code']?.toString() ?? 'internal',
          error['message']?.toString() ?? 'Erreur inattendue du serveur.',
        ),
      );
      return;
    }
    completer.complete(asMap(envelope['data']));
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(heartbeatInterval, (_) {
      if (_socket == null) return;
      request('ping').catchError((Object _) => <String, dynamic>{});
    });
  }

  void _handleDisconnect(Object? reason) {
    if (_disposed) return;
    final wasConnected = _socket != null;
    _generation++;
    _socket = null;
    _subscription?.cancel();
    _subscription = null;
    _buffer.clear();
    _heartbeat?.cancel();
    _heartbeat = null;
    final pending = List<Completer<Map<String, dynamic>>>.from(_pending.values);
    _pending.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) {
        completer.completeError(
          const HemoraException(
            'offline',
            'Connexion perdue. Une reconnexion automatique est en cours.',
          ),
        );
      }
    }
    if (wasConnected && !_manualClose) {
      _setState(ClientState.disconnected);
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_disposed || _manualClose || _reconnectTimer != null) return;
    final seconds = (1 << _attempt.clamp(0, 4)).clamp(1, 30);
    _attempt++;
    _setState(ClientState.reconnecting);
    _reconnectTimer = Timer(Duration(seconds: seconds), () async {
      _reconnectTimer = null;
      try {
        await connect();
        final callback = onReconnected;
        if (callback != null) await callback();
      } catch (_) {
        _scheduleReconnect();
      }
    });
  }

  Future<void> disconnect() async {
    _manualClose = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    _generation++;
    final socket = _socket;
    _socket = null;
    await _subscription?.cancel();
    _subscription = null;
    if (socket != null) {
      try {
        await socket.flush();
      } catch (_) {}
      socket.destroy();
    }
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(
          const HemoraException('offline', 'Connexion fermée.'),
        );
      }
    }
    _pending.clear();
    _buffer.clear();
    _setState(ClientState.disconnected);
  }

  void _setState(ClientState state) {
    if (_state == state) return;
    _state = state;
    if (!_states.isClosed) _states.add(state);
  }

  Future<void> dispose() async {
    _disposed = true;
    await disconnect();
    await _events.close();
    await _states.close();
  }
}
