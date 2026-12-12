// Contrat commun du client Hémora.
//
// Deux implémentations existent :
//  - HemoraClientProcess : le client Go (desktop), qui tient la connexion
//    TCP/TLS et le protocole. C'est la version utilisée sous Windows.
//  - HemoraClientSocket : l'ancien client Dart, conservé pour Android et iOS,
//    où lancer un programme externe n'est pas prévu par Flutter.

import 'dart:async';
import 'dart:io';

import 'client_process.dart';
import 'client_socket.dart';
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

abstract class HemoraClient {
  /// Constructeur des implémentations concrètes.
  HemoraClient.base();

  /// Desktop : le client Go. Mobile : le client Dart (pas de processus fils).
  factory HemoraClient() {
    if (Platform.isAndroid || Platform.isIOS) return HemoraClientSocket();
    return HemoraClientProcess();
  }

  String host = '127.0.0.1';
  int port = 8000;
  bool tls = true;

  /// En démonstration le serveur utilise un certificat auto-signé.
  /// En production, passer cette option à false.
  bool allowBadCertificate = true;

  /// Appelé après une reconnexion réussie (le client doit se ré-authentifier).
  Future<void> Function()? onReconnected;

  Stream<ServerEvent> get events;
  Stream<ClientState> get states;
  ClientState get state;
  bool get isConnected;

  Future<void> connect();
  Future<Map<String, dynamic>> request(
    String type, [
    Map<String, dynamic>? data,
  ]);
  Future<void> disconnect();
  Future<void> dispose();
}
