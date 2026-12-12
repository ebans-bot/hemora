// Point d'entrée du client Hémora.
//
// Sous Windows et Linux, la communication est faite par le client Go
// (hemora-client), piloté par HemoraClientProcess. Sous Android et iOS, où
// Flutter ne lance pas de programme externe, HemoraClientSocket parle le même
// protocole en Dart.

export 'client_base.dart';
