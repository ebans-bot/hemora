// Client Go piloté par l'interface.
//
// Le programme hemora-client (écrit en Go) tient la connexion TCP/TLS et parle
// le protocole Hémora. Cette classe lui transmet les demandes par stdin et lit
// ses réponses par stdout, une ligne JSON par message. Aucun code réseau ne
// reste ici : l'interface ne fait qu'afficher.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'client_base.dart';
import 'protocol.dart';

class HemoraClientProcess extends HemoraClient {
  HemoraClientProcess() : super.base();

  static const Duration _connectTimeout = Duration(seconds: 12);
  static const Duration _requestTimeout = Duration(seconds: 25);

  final StreamController<ServerEvent> _events =
      StreamController<ServerEvent>.broadcast();
  final StreamController<ClientState> _states =
      StreamController<ClientState>.broadcast();
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  final Map<String, Completer<void>> _control = {};

  Process? _process;
  StreamSubscription<String>? _lines;
  ClientState _state = ClientState.disconnected;
  int _sequence = 0;
  bool _disposed = false;
  String? _startupError;

  @override
  Stream<ServerEvent> get events => _events.stream;

  @override
  Stream<ClientState> get states => _states.stream;

  @override
  ClientState get state => _state;

  @override
  bool get isConnected => _state == ClientState.connected;

  @override
  Future<void> connect() async {
    if (_state == ClientState.connected) return;
    await _start();
    _send(<String, dynamic>{
      'op': 'configure',
      'host': host,
      'port': port,
      'tls': tls,
      'allow_bad_cert': allowBadCertificate,
    });
    final rid = _nextId();
    final done = Completer<void>();
    _control[rid] = done;
    _send(<String, dynamic>{'op': 'connect', 'rid': rid});
    try {
      await done.future.timeout(_connectTimeout);
      // L'accusé de réception peut précéder la ligne d'état : la connexion
      // est ouverte dès que le client Go a répondu ok.
      _setState(ClientState.connected);
    } on TimeoutException {
      _control.remove(rid);
      _setState(ClientState.disconnected);
      throw const HemoraException(
        'offline',
        'Le client Go ne répond pas. Vérifiez qu’il est bien présent à côté de l’application.',
      );
    }
  }

  @override
  Future<Map<String, dynamic>> request(
    String type, [
    Map<String, dynamic>? data,
  ]) async {
    if (_process == null) {
      throw const HemoraException(
        'offline',
        'Connexion au serveur interrompue. Vérifiez que le serveur Hémora est démarré.',
      );
    }
    final rid = _nextId();
    final completer = Completer<Map<String, dynamic>>();
    _pending[rid] = completer;
    _send(<String, dynamic>{
      'op': 'request',
      'rid': rid,
      'type': type,
      'data': ?data,
    });
    return completer.future.timeout(
      _requestTimeout,
      onTimeout: () {
        _pending.remove(rid);
        throw const HemoraException(
          'timeout',
          'Le serveur ne répond pas. Vérifiez votre connexion puis réessayez.',
        );
      },
    );
  }

  @override
  Future<void> disconnect() async {
    if (_process == null) return;
    final rid = _nextId();
    final done = Completer<void>();
    _control[rid] = done;
    _send(<String, dynamic>{'op': 'disconnect', 'rid': rid});
    try {
      await done.future.timeout(const Duration(seconds: 3));
    } catch (_) {
      _control.remove(rid);
    }
    // Le client Go a déjà fermé la socket : l'état local suit sans attendre
    // la ligne d'état, qui peut arriver après l'accusé de réception.
    _setState(ClientState.disconnected);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final process = _process;
    _process = null;
    if (process != null) {
      try {
        process.stdin.writeln(jsonEncode(<String, dynamic>{'op': 'quit'}));
        await process.stdin.flush();
      } catch (_) {}
      await _lines?.cancel();
      _lines = null;
      await process.exitCode.timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          process.kill();
          return -1;
        },
      );
    }
    await _events.close();
    await _states.close();
  }

  // ---------- processus et lignes JSON ----------

  Future<void> _start() async {
    if (_process != null) return;
    final exe = _locateExecutable();
    final process = await Process.start(
      exe,
      const <String>[],
      workingDirectory: File(exe).parent.path,
    );
    _process = process;
    _startupError = null;
    _lines = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_onLine, onError: (Object error) => _onExit());
    process.stderr
        .transform(utf8.decoder)
        .listen((line) => stderr.writeln('[client go] $line'));
    process.exitCode.then((_) => _onExit());
  }

  String _locateExecutable() {
    final name = Platform.isWindows ? 'hemora-client.exe' : 'hemora-client';
    final separator = Platform.pathSeparator;
    final beside = File(Platform.resolvedExecutable).parent.path;
    final candidates = <String>[
      if ((Platform.environment['HEMORA_CLIENT_EXE'] ?? '').isNotEmpty)
        Platform.environment['HEMORA_CLIENT_EXE']!,
      '$beside$separator$name',
      '${Directory.current.path}$separator$name',
      '${Directory.current.path}$separator..$separator'
          'livraison${separator}windows${separator}client$separator$name',
    ];
    for (final candidate in candidates) {
      if (File(candidate).existsSync()) return candidate;
    }
    throw const HemoraException(
      'offline',
      'Client Go introuvable : hemora-client.exe doit se trouver à côté de l’application.',
    );
  }

  void _send(Map<String, dynamic> message) {
    final process = _process;
    if (process == null) return;
    try {
      process.stdin.writeln(jsonEncode(message));
    } catch (error) {
      _startupError = error.toString();
    }
  }

  String _nextId() => 'ui-${++_sequence}';

  void _onLine(String line) {
    if (line.trim().isEmpty) return;
    Map<String, dynamic> message;
    try {
      message = (jsonDecode(line) as Map).cast<String, dynamic>();
    } catch (_) {
      return;
    }
    switch (message['kind']) {
      case 'state':
        _applyState(message);
      case 'response':
        _applyResponse(message);
      case 'event':
        final name = message['event']?.toString() ?? '';
        if (name.isNotEmpty && !_events.isClosed) {
          _events.add(ServerEvent(name, asMap(message['data'])));
        }
    }
  }

  void _applyState(Map<String, dynamic> message) {
    final raw = message['state']?.toString() ?? 'disconnected';
    final next = ClientState.values.firstWhere(
      (value) => value.name == raw,
      orElse: () => ClientState.disconnected,
    );
    _setState(next);
    if (next == ClientState.connected && message['reconnected'] == true) {
      final callback = onReconnected;
      if (callback != null) unawaited(callback());
    }
  }

  void _applyResponse(Map<String, dynamic> message) {
    final rid = message['rid']?.toString() ?? '';
    final control = _control.remove(rid);
    final ok = message['ok'] != false;
    if (control != null) {
      if (ok) {
        control.complete();
      } else {
        control.completeError(_error(message));
      }
      return;
    }
    final pending = _pending.remove(rid);
    if (pending == null) return;
    if (ok) {
      pending.complete(asMap(message['data']));
    } else {
      pending.completeError(_error(message));
    }
  }

  HemoraException _error(Map<String, dynamic> message) {
    final error = asMap(message['error']);
    return HemoraException(
      error['code']?.toString() ?? 'internal',
      error['message']?.toString() ?? 'Erreur inattendue du serveur.',
    );
  }

  void _onExit() {
    _process = null;
    _lines = null;
    final pending = List<Completer<Map<String, dynamic>>>.from(_pending.values);
    _pending.clear();
    for (final completer in pending) {
      if (!completer.isCompleted) {
        completer.completeError(
          const HemoraException('offline', 'Le client Go s’est arrêté.'),
        );
      }
    }
    for (final completer in _control.values) {
      if (!completer.isCompleted) {
        completer.completeError(
          HemoraException(
            'offline',
            _startupError ?? 'Le client Go s’est arrêté.',
          ),
        );
      }
    }
    _control.clear();
    _setState(ClientState.disconnected);
  }

  void _setState(ClientState next) {
    if (_state == next) return;
    _state = next;
    if (!_states.isClosed) _states.add(next);
  }
}
