// Test de bout en bout du client Go, piloté par Dart.
//
// L'application desktop lance hemora-client.exe et lui parle par stdin/stdout.
// Ce test fait la même chose contre un vrai serveur Hémora.
//
//	HEMORA_SMOKE=1 HEMORA_CLIENT_EXE=.../hemora-client.exe \
//	  flutter test test/go_client_test.dart
//
// Le serveur doit écouter sur 127.0.0.1:8000 avec HEMORA_DEV=true.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hemora_app/core/client_base.dart';
import 'package:hemora_app/core/client_process.dart';
import 'package:hemora_app/core/protocol.dart';

void main() {
  test('client Go : connexion, code, session, profil', () async {
    if (Platform.environment['HEMORA_SMOKE'] != '1') {
      markTestSkipped('définir HEMORA_SMOKE=1 et démarrer le serveur');
      return;
    }

    final client = HemoraClientProcess()
      ..host = '127.0.0.1'
      ..port = 8000
      ..tls = true
      ..allowBadCertificate = true;
    addTearDown(client.dispose);

    await client.connect();
    expect(client.state, ClientState.connected);

    final sent = await client.request('auth_request_code', <String, dynamic>{
      'phone': '+237690000321',
      'role': 'client',
      'full_name': 'Test Dart vers Go',
    });
    final code = sent['dev_code']?.toString() ?? '';
    expect(code, isNotEmpty, reason: 'serveur sans HEMORA_DEV=true ?');

    final verified = await client.request('auth_verify_code', <String, dynamic>{
      'phone': '+237690000321',
      'code': code,
      'role': 'client',
      'full_name': 'Test Dart vers Go',
    });
    expect(verified['token'], isNotEmpty);

    final profile = await client.request('profile_get');
    expect(profile['user'], isA<Map>());

    final ping = await client.request('ping');
    expect(ping['version'], 1);

    // Une erreur du serveur remonte comme HemoraException, pas comme plantage.
    await expectLater(
      client.request('message_inexistant'),
      throwsA(isA<HemoraException>()),
    );
    expect(client.isConnected, isTrue);

    await client.disconnect();
    expect(client.state, ClientState.disconnected);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
