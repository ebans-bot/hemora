// Petite couche de persistance locale (préférences + jeton de session).

import 'package:shared_preferences/shared_preferences.dart';

/// Hôte par défaut. `HEMORA_HOST` fige l'adresse du serveur à la compilation
/// d'un paquet destiné au réseau local (`--dart-define=HEMORA_HOST=192.168.1.10`) ;
/// l'adresse reste modifiable dans les réglages.
const String defaultServerHost = String.fromEnvironment(
  'HEMORA_HOST',
  defaultValue: '127.0.0.1',
);

class AppSettings {
  const AppSettings({
    this.host = defaultServerHost,
    this.port = 7070,
    this.tls = true,
    this.allowBadCertificate = true,
    this.phone = '',
    this.introSeen = false,
  });

  final String host;
  final int port;
  final bool tls;
  final bool allowBadCertificate;

  final String phone;

  /// Vrai une fois que le parcours de présentation a été terminé.
  final bool introSeen;

  AppSettings copyWith({
    String? host,
    int? port,
    bool? tls,
    bool? allowBadCertificate,
    String? phone,
    bool? introSeen,
  }) => AppSettings(
    host: host ?? this.host,
    port: port ?? this.port,
    tls: tls ?? this.tls,
    allowBadCertificate: allowBadCertificate ?? this.allowBadCertificate,
    phone: phone ?? this.phone,
    introSeen: introSeen ?? this.introSeen,
  );
}

class AppStorage {
  static const _kHost = 'hemora.host';
  static const _kPort = 'hemora.port';
  static const _kTls = 'hemora.tls';
  static const _kAllowBad = 'hemora.allow_bad_certificate';
  static const _kPhone = 'hemora.phone';
  static const _kToken = 'hemora.token';
  static const _kIntroSeen = 'hemora.intro_seen';

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return AppSettings(
      host: prefs.getString(_kHost) ?? defaultServerHost,
      port: prefs.getInt(_kPort) ?? 7070,
      tls: prefs.getBool(_kTls) ?? true,
      allowBadCertificate: prefs.getBool(_kAllowBad) ?? true,
      phone: prefs.getString(_kPhone) ?? '',
      introSeen: prefs.getBool(_kIntroSeen) ?? false,
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kHost, settings.host);
    await prefs.setInt(_kPort, settings.port);
    await prefs.setBool(_kTls, settings.tls);
    await prefs.setBool(_kAllowBad, settings.allowBadCertificate);
    await prefs.setString(_kPhone, settings.phone);
    await prefs.setBool(_kIntroSeen, settings.introSeen);
  }

  Future<String?> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_kToken);
    return (token == null || token.isEmpty) ? null : token;
  }

  Future<void> saveToken(String? token) async {
    final prefs = await SharedPreferences.getInstance();
    if (token == null || token.isEmpty) {
      await prefs.remove(_kToken);
    } else {
      await prefs.setString(_kToken, token);
    }
  }
}
