// Conversions tolérantes des valeurs JSON renvoyées par le serveur.
//
// Les écrans importent uniquement ce fichier : les fonctions d'accès aux objets
// JSON sont définies ici (elles délèguent à core/protocol.dart) pour qu'aucun
// écran ne dépende d'une réexportation.

import '../core/protocol.dart' as core;

/// Normalise une valeur JSON en objet.
Map<String, dynamic> asMap(dynamic value) => core.asMap(value);

/// Normalise une valeur JSON en liste d'objets.
List<Map<String, dynamic>> asMapList(dynamic value) => core.asMapList(value);

String str(dynamic value) {
  if (value == null) return '';
  return value.toString();
}

double number(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

int integer(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

bool boolean(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final raw = value?.toString().toLowerCase();
  return raw == 'true' || raw == '1';
}

DateTime? date(dynamic value) {
  if (value == null) return null;
  final raw = value.toString();
  if (raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toLocal();
}

List<String> strings(dynamic value) {
  if (value is List) return value.map((item) => item.toString()).toList();
  return const <String>[];
}
