// Enveloppes et trames du protocole Hémora v1.
//
// Chaque message est encodé en JSON et précédé de sa longueur sur 4 octets
// big-endian. Le contrat complet est décrit dans docs/protocole.md.

import 'dart:convert';
import 'dart:typed_data';

const int protocolVersion = 1;
const int maxFrameSize = 1 << 20; // 1 Mio

/// Erreur renvoyée par le serveur, ou erreur locale de transport.
class HemoraException implements Exception {
  const HemoraException(this.code, this.message);

  final String code;
  final String message;

  bool get isPendingValidation => code == 'pending_validation';
  bool get isUnauthorized => code == 'unauthorized';
  bool get isForbidden => code == 'forbidden';
  bool get isOffline => code == 'offline';
  bool get isTimeout => code == 'timeout';

  @override
  String toString() => message;
}

/// Événement poussé par le serveur (alert_offer, stock_update, ...).
class ServerEvent {
  const ServerEvent(this.event, this.data);

  final String event;
  final Map<String, dynamic> data;
}

/// Normalise une valeur JSON en objet.
Map<String, dynamic> asMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  return const <String, dynamic>{};
}

/// Normalise une valeur JSON en liste d'objets.
List<Map<String, dynamic>> asMapList(dynamic value) {
  if (value is List) {
    return value.map(asMap).where((m) => m.isNotEmpty).toList();
  }
  return const <Map<String, dynamic>>[];
}

/// Encode une enveloppe en trame prête à écrire sur la socket.
Uint8List encodeFrame(Map<String, dynamic> envelope) {
  final payload = utf8.encode(jsonEncode(envelope));
  if (payload.length > maxFrameSize) {
    throw const HemoraException(
      'bad_request',
      'Message trop volumineux pour le protocole.',
    );
  }
  final frame = Uint8List(4 + payload.length);
  ByteData.sublistView(frame).setUint32(0, payload.length, Endian.big);
  frame.setRange(4, frame.length, payload);
  return frame;
}

/// Décode le corps JSON d'une trame déjà extraite.
Map<String, dynamic> decodeFrame(Uint8List payload) {
  final decoded = jsonDecode(utf8.decode(payload));
  if (decoded is! Map) {
    throw const FormatException('Enveloppe JSON invalide');
  }
  return decoded.cast<String, dynamic>();
}
