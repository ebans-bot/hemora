// Tests unitaires du protocole binaire Hémora.
//
// On vérifie l'encodage/décodage des trames et la tolérance des conversions
// JSON, sans dépendre d'une connexion réseau.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hemora_app/core/protocol.dart' hide asMap, asMapList;
import 'package:hemora_app/models/protocol_helpers.dart';

void main() {
  test('une trame encode sa longueur en big-endian', () {
    final frame = encodeFrame(<String, dynamic>{
      'v': 1,
      'id': 'req_1',
      'type': 'ping',
    });

    final length = ByteData.sublistView(frame).getUint32(0, Endian.big);
    expect(length, frame.length - 4);

    final decoded = decodeFrame(Uint8List.sublistView(frame, 4));
    expect(decoded['type'], 'ping');
    expect(decoded['id'], 'req_1');
  });

  test('le décodage refuse un corps non-objet', () {
    final payload = Uint8List.fromList(utf8.encode('[1, 2, 3]'));
    expect(() => decodeFrame(payload), throwsA(isA<FormatException>()));
  });

  test('les conversions tolèrent les valeurs absentes', () {
    expect(str(null), '');
    expect(integer('12'), 12);
    expect(number('3.5'), 3.5);
    expect(boolean('true'), isTrue);
    expect(date(''), isNull);
    expect(strings(<dynamic>['a', 'b']), <String>['a', 'b']);
  });

  test('asMap normalise les objets JSON', () {
    expect(asMap(<String, dynamic>{'a': 1})['a'], 1);
    expect(asMap(null), isEmpty);
    expect(
      asMapList(<dynamic>[
        <String, dynamic>{'id': 'x'},
      ]).first['id'],
      'x',
    );
  });
}
