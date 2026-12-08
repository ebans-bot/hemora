// Rôle de l'application : deux applications, une par acteur (D1).
//
// Le rôle n'est jamais choisi à l'écran. Chaque build est dédié à un acteur
// (`flutter run --flavor client|hospital`) : Flutter transmet le flavor à Dart
// via FLUTTER_APP_FLAVOR, et un compte du mauvais type est refusé à la
// connexion. Les deux applications partagent le même serveur et la même base.

enum AppRole { client, hospital }

extension AppRoleText on AppRole {
  /// Valeur attendue par le serveur (`client` | `hospital`).
  String get wire => this == AppRole.hospital ? 'hospital' : 'client';

  /// Nom de l'application installée.
  String get appName =>
      this == AppRole.hospital ? 'Hémora Hôpital' : 'Hémora Client';

  /// Ce que fait cette application, affiché sur l'écran de connexion.
  String get hint => this == AppRole.hospital
      ? 'Gérez le stock, les demandes, les propositions reçues et les '
            'résultats du centre de santé.'
      : 'Recevez les alertes des centres proches, suivez vos dons et proposez '
            'un don ou une collecte à un hôpital.';
}

/// Rôle déduit du build. `HEMORA_ROLE` permet de forcer un rôle hors flavor
/// (tests, exécution sur un appareil sans configuration Android).
AppRole appRoleFromBuild() {
  const String explicit = String.fromEnvironment('HEMORA_ROLE');
  const String flavor = String.fromEnvironment('FLUTTER_APP_FLAVOR');
  final String value = explicit.isNotEmpty ? explicit : flavor;
  return value == 'hospital' ? AppRole.hospital : AppRole.client;
}
