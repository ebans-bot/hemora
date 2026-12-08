// État global de l'application : session, connexion, profil et événements.
//
// L'écran racine observe ce contrôleur : dès qu'un utilisateur est authentifié,
// il affiche la coquille correspondant à son rôle.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../app_role.dart';
import '../models/models.dart';
import '../models/protocol_helpers.dart';
import '../core/client.dart';
import '../core/protocol.dart' hide asMap, asMapList;
import '../core/storage.dart';

class SessionController extends ChangeNotifier {
  SessionController(this.storage, {required this.role});

  final AppStorage storage;

  /// Acteur servi par cette application : un compte de l'autre rôle est refusé.
  final AppRole role;
  final HemoraClient client = HemoraClient();

  AppSettings settings = const AppSettings();
  AppUser? user;
  DonorProfile? donor;
  Hospital? hospital;
  String? token;

  bool booting = true;
  bool busy = false;
  ClientState connection = ClientState.disconnected;
  int dataRevision = 0;
  int unreadNotifications = 0;
  String? loginNotice;

  final StreamController<ServerEvent> _notices =
      StreamController<ServerEvent>.broadcast();
  StreamSubscription<ClientState>? _stateSubscription;
  StreamSubscription<ServerEvent>? _eventSubscription;

  Stream<ServerEvent> get notices => _notices.stream;
  bool get isAuthenticated => user != null && token != null;
  String get displayName => user?.fullName ?? '';

  Future<void> boot() async {
    settings = await storage.loadSettings();
    _configureClient();
    _bindStreams();
    final saved = await storage.loadToken();
    if (saved == null) {
      booting = false;
      notifyListeners();
      return;
    }
    token = saved;
    try {
      await client.connect();
      final data = await client.request('auth_token', <String, dynamic>{
        'token': saved,
      });
      _applyAuth(data);
    } catch (error) {
      token = null;
      await client.disconnect();
      await storage.saveToken(null);
      loginNotice = error is HemoraException
          ? error.message
          : 'Session expirée. Reconnectez-vous.';
    }
    booting = false;
    notifyListeners();
  }

  void _configureClient() {
    client.host = settings.host;
    client.port = settings.port;
    client.tls = settings.tls;
    client.allowBadCertificate = settings.allowBadCertificate;
    client.onReconnected = _onReconnected;
  }

  void _bindStreams() {
    _stateSubscription ??= client.states.listen((state) {
      connection = state;
      notifyListeners();
    });
    _eventSubscription ??= client.events.listen(_onEvent);
  }

  Future<void> _onReconnected() async {
    final saved = token;
    if (saved == null) return;
    try {
      await client.request('auth_token', <String, dynamic>{'token': saved});
      dataRevision++;
      await refreshUnread();
      notifyListeners();
    } on HemoraException catch (error) {
      if (error.isUnauthorized || error.isForbidden) {
        await forceLogout('Session expirée. Reconnectez-vous.');
      } else {
        await forceLogout(error.message);
      }
    }
  }

  void _onEvent(ServerEvent event) {
    if (event.event == 'notification') {
      unreadNotifications++;
    } else {
      dataRevision++;
    }
    if (!_notices.isClosed) _notices.add(event);
    notifyListeners();
  }

  Future<void> updateServer({
    required String host,
    required int port,
    required bool tls,
    required bool allowBadCertificate,
  }) async {
    settings = settings.copyWith(
      host: host.trim(),
      port: port,
      tls: tls,
      allowBadCertificate: allowBadCertificate,
    );
    await storage.saveSettings(settings);
    _configureClient();
    await client.disconnect();
    notifyListeners();
  }

  /// Enregistre la fin (ou la reprise) du parcours de présentation.
  Future<void> setIntroSeen(bool value) async {
    if (settings.introSeen == value) return;
    settings = settings.copyWith(introSeen: value);
    await storage.saveSettings(settings);
    notifyListeners();
  }

  Future<void> rememberDraft({String? phone}) async {
    settings = settings.copyWith(phone: phone ?? settings.phone);
    await storage.saveSettings(settings);
  }

  Future<void> _ensureConnected() async {
    if (client.isConnected) return;
    try {
      await client.connect();
    } catch (_) {
      throw HemoraException(
        'offline',
        'Impossible de joindre ${settings.host}:${settings.port}. '
            'Démarrez le serveur Hémora puis réessayez.',
      );
    }
  }

  Future<Map<String, dynamic>> requestCode({
    required String phone,
    required String role,
    String fullName = '',
  }) async {
    await _ensureConnected();
    final result = await client.request('auth_request_code', <String, dynamic>{
      'phone': phone,
      'role': role,
      if (fullName.trim().isNotEmpty) 'full_name': fullName.trim(),
    });
    await rememberDraft(phone: phone);
    return result;
  }

  Future<void> verifyCode({
    required String phone,
    required String code,
    required String role,
    String fullName = '',
    String city = '',
    String bloodGroup = '',
    String rh = '',
    double lat = 0,
    double lng = 0,
  }) async {
    await _ensureConnected();
    final data = await client.request('auth_verify_code', <String, dynamic>{
      'phone': phone,
      'code': code,
      'role': role,
      if (fullName.trim().isNotEmpty) 'full_name': fullName.trim(),
      if (city.trim().isNotEmpty) 'city': city.trim(),
      if (bloodGroup.isNotEmpty) 'blood_group': bloodGroup,
      if (rh.isNotEmpty) 'rh': rh,
      if (lat != 0) 'lat': lat,
      if (lng != 0) 'lng': lng,
    });
    _applyAuth(data);
    await storage.saveToken(token);
    await refreshUnread();
    notifyListeners();
  }

  void _applyAuth(Map<String, dynamic> data) {
    final AppUser parsed = AppUser.fromJson(asMap(data['user']));
    if (parsed.role != role.wire) {
      throw HemoraException(
        'role_mismatch',
        parsed.role == 'hospital'
            ? 'Ce numéro est un compte hôpital : ouvrez l’application Hémora '
                  'Hôpital.'
            : 'Ce numéro est un compte client : ouvrez l’application Hémora '
                  'Client.',
      );
    }
    token = str(data['token']);
    user = parsed;
    donor = data['donor'] == null
        ? null
        : DonorProfile.fromJson(asMap(data['donor']));
    hospital = data['hospital'] == null
        ? null
        : Hospital.fromJson(asMap(data['hospital']));
    loginNotice = null;
  }

  /// Envoie une requête authentifiée. Reconnecte la socket si nécessaire,
  /// puis restaure la session avec le jeton conservé.
  Future<Map<String, dynamic>> api(
    String type, [
    Map<String, dynamic>? data,
  ]) async {
    if (!client.isConnected) {
      await _ensureConnected();
      final saved = token;
      if (saved != null && user != null) {
        await client.request('auth_token', <String, dynamic>{'token': saved});
      }
    }
    return client.request(type, data);
  }

  Future<void> refreshProfile() async {
    if (!isAuthenticated) return;
    try {
      final data = await api('profile_get');
      user = AppUser.fromJson(asMap(data['user']));
      donor = data['donor'] == null
          ? null
          : DonorProfile.fromJson(asMap(data['donor']));
      hospital = data['hospital'] == null
          ? null
          : Hospital.fromJson(asMap(data['hospital']));
      notifyListeners();
    } catch (_) {
      // Le profil sera rafraîchi à la prochaine ouverture d'écran.
    }
  }

  Future<void> refreshUnread() async {
    if (!isAuthenticated) return;
    try {
      final data = await api('notification_list', <String, dynamic>{
        'unread_only': true,
      });
      unreadNotifications = asMapList(data['notifications']).length;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> logout() async {
    try {
      if (client.isConnected) await client.request('auth_logout');
    } catch (_) {}
    await forceLogout(null);
  }

  Future<void> forceLogout(String? message) async {
    user = null;
    donor = null;
    hospital = null;
    token = null;
    unreadNotifications = 0;
    dataRevision++;
    loginNotice = message;
    await storage.saveToken(null);
    await client.disconnect();
    notifyListeners();
  }

  @override
  void dispose() {
    _stateSubscription?.cancel();
    _eventSubscription?.cancel();
    _notices.close();
    client.dispose();
    super.dispose();
  }
}
