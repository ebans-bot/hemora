// Connexion par téléphone puis code SMS.
//
// L'écran présente d'abord le service (photographie, marque, rôles), puis
// demande le numéro, puis le code. Les réglages techniques (serveur, mode
// démonstration) restent masqués derrière une feuille de réglages : seuls les
// éléments du parcours utilisateur sont visibles.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_role.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../models/protocol_helpers.dart';
import '../state/session.dart';
import '../widgets/pickers.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.session,
    required this.role,
    this.onReplayIntro,
  });

  final SessionController session;

  /// Application ouverte : un seul acteur, choisi par le build (pas à l'écran).
  final AppRole role;

  /// Relance le parcours de présentation (depuis les réglages).
  final VoidCallback? onReplayIntro;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _fullName = TextEditingController();
  final TextEditingController _code = TextEditingController();
  final FocusNode _codeFocus = FocusNode();
  late final TextEditingController _host;
  late final TextEditingController _port;

  int _phase = 0;
  /// Acteur servi par ce build : la connexion ne propose aucun choix de rôle.
  String get _role => widget.role.wire;
  bool _tls = true;
  bool _allowBadCertificate = true;
  bool _busy = false;
  String? _error;
  bool _existingUser = false;
  String _accountStatus = '';
  String _group = 'O';
  String _rh = '+';
  String _city = 'Yaoundé';
  bool _showRegistration = false;

  Timer? _resendTimer;
  int _resendIn = 0;

  @override
  void initState() {
    super.initState();
    final settings = widget.session.settings;
    _host = TextEditingController(text: settings.host);
    _port = TextEditingController(text: settings.port.toString());
    _tls = settings.tls;
    _allowBadCertificate = settings.allowBadCertificate;
    _phone.text = _localPhone(settings.phone);
    _phone.addListener(_onPhoneChanged);
    _code.addListener(_onCodeChanged);
    if (widget.session.loginNotice != null) {
      _error = widget.session.loginNotice;
    }
  }

  /// Si un numéro international est collé ou saisi, le préfixe pays déjà
  /// affiché (`+237 `) serait doublé : on retire les trois chiffres en trop.
  void _onPhoneChanged() {
    final String digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 9 && digits.startsWith('237')) {
      final String cleaned = digits.substring(3);
      _phone.value = TextEditingValue(
        text: cleaned,
        selection: TextSelection.collapsed(offset: cleaned.length),
      );
    }
  }

  void _onCodeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _phone.dispose();
    _fullName.dispose();
    _code.dispose();
    _codeFocus.dispose();
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  CityPreset get _cityPreset => cityPresets.firstWhere(
    (CityPreset preset) => preset.name == _city,
    orElse: () => cityPresets.first,
  );

  String get _shortPhone {
    final String value = _fullPhone();
    return value.length <= 5 ? 'votre numéro' : value;
  }

  /// Numéro complet au format international, quel que soit le format saisi.
  String _fullPhone() {
    String digits = _phone.text.replaceAll(RegExp(r'[^0-9+]'), '');
    if (digits.startsWith('+237')) return digits;
    if (digits.startsWith('237') && digits.length > 9) return '+$digits';
    digits = digits.replaceAll('+', '');
    return '+237$digits';
  }

  /// Affichage local : le préfixe +237 est déjà présent dans le champ.
  String _localPhone(String phone) {
    final String digits = phone.replaceAll(' ', '').trim();
    if (digits.startsWith('+237')) {
      return digits.substring(4);
    }
    if (digits.startsWith('237') && digits.length > 9) {
      return digits.substring(3);
    }
    return digits;
  }

  Future<bool> _applyServerSettings() async {
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    if (host.isEmpty) {
      setState(() => _error = 'Adresse du serveur obligatoire.');
      return false;
    }
    if (port == null || port <= 0 || port > 65535) {
      setState(() => _error = 'Port invalide (ex. 7070).');
      return false;
    }
    final settings = widget.session.settings;
    if (settings.host != host ||
        settings.port != port ||
        settings.tls != _tls ||
        settings.allowBadCertificate != _allowBadCertificate) {
      await widget.session.updateServer(
        host: host,
        port: port,
        tls: _tls,
        allowBadCertificate: _allowBadCertificate,
      );
    }
    return true;
  }

  void _startResendCountdown() {
    _resendTimer?.cancel();
    setState(() => _resendIn = 30);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendIn -= 1;
        if (_resendIn <= 0) timer.cancel();
      });
    });
  }

  Future<void> _requestCode() async {
    FocusScope.of(context).unfocus();
    final phone = _fullPhone();
    if (phone.length < 12) {
      setState(() => _error = 'Entrez un numéro de téléphone valide.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _applyServerSettings()) {
        return;
      }
      final result = await widget.session.requestCode(
        phone: phone,
        role: _role,
        fullName: _fullName.text,
      );
      final devCode = str(result['dev_code']);
      if (!mounted) return;
      setState(() {
        _phase = 1;
        _existingUser = boolean(result['existing_user']);
        _accountStatus = str(result['account_status']);
        // Le serveur local ne passe pas par une passerelle SMS : le code qu'il
        // génère est affiché tel quel, comme le message reçu.
        _code.text = devCode;
        _error = null;
        _showRegistration = false;
      });
      _startResendCountdown();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _codeFocus.requestFocus();
      });
    } catch (error) {
      if (mounted) setState(() => _error = errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyCode() async {
    FocusScope.of(context).unfocus();
    final code = _code.text.trim();
    if (code.length < 4) {
      setState(() => _error = 'Saisissez le code reçu par SMS.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.verifyCode(
        phone: _fullPhone(),
        code: code,
        role: _role,
        fullName: _fullName.text,
        city: _role == 'client' ? _city : '',
        bloodGroup: _role == 'client' ? _group : '',
        rh: _role == 'client' ? _rh : '',
        lat: _role == 'client' ? _cityPreset.lat : 0,
        lng: _role == 'client' ? _cityPreset.lng : 0,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is Exception && errorText(error).contains('attente')
            ? 'Votre compte est en attente de validation par un hôpital. '
                  'Un membre du personnel doit activer votre compte.'
            : errorText(error);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSettings() async {
    final _ServerSettings? result = await showModalBottomSheet<_ServerSettings>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (BuildContext context) => _ServerSettingsSheet(
        host: _host.text,
        port: _port.text,
        tls: _tls,
        allowBadCertificate: _allowBadCertificate,
        canReplayIntro: widget.onReplayIntro != null,
      ),
    );
    if (!mounted || result == null) return;
    if (result.replayIntro) {
      widget.onReplayIntro?.call();
      return;
    }
    _host.text = result.host;
    _port.text = result.port;
    setState(() {
      _tls = result.tls;
      _allowBadCertificate = result.allowBadCertificate;
    });
    await _applyServerSettings();
  }

  void _backToPhone() {
    setState(() {
      _phase = 0;
      _error = null;
      _existingUser = false;
      _accountStatus = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: hemoraSand,
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool wide = constraints.maxWidth >= 820;
          if (wide) {
            return Row(
              children: <Widget>[
                Expanded(flex: 5, child: _Hero(onSettings: _openSettings)),
                Expanded(
                  flex: 4,
                  child: Container(
                    color: Colors.white,
                    child: SafeArea(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(32, 28, 32, 32),
                            child: _buildForm(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          final double heroHeight = (constraints.maxHeight * 0.38).clamp(
            250.0,
            340.0,
          );
          return Stack(
            children: <Widget>[
              Positioned.fill(
                child: _Hero(onSettings: _openSettings, height: heroHeight),
              ),
              Positioned(
                top: heroHeight - 26,
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  decoration: const BoxDecoration(
                    color: hemoraSand,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(28),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 26, 22, 30),
                      child: _buildForm(),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildForm() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      child: _phase == 0 ? _buildPhoneStep() : _buildCodeStep(),
    );
  }

  // ---------- étape 1 : numéro ----------

  Widget _buildPhoneStep() {
    return Column(
      key: const ValueKey<String>('phone'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const Text(
          'Connexion',
          style: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Entrez votre numéro : nous vous envoyons un code de vérification '
          'par SMS. Aucun mot de passe à retenir.',
          style: TextStyle(fontSize: 13, color: Color(0xFF6F625D), height: 1.5),
        ),
        const SizedBox(height: 22),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: hemoraRed.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: hemoraRed.withValues(alpha: 0.30)),
            ),
            child: Text(
              widget.role.appName,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: hemoraRed,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          widget.role.hint,
          style: const TextStyle(
            fontSize: 11.5,
            color: Color(0xFF8D7E77),
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
          ],
          decoration: const InputDecoration(
            labelText: 'Numéro de téléphone',
            hintText: '6 90 00 00 02',
            prefixText: '+237 ',
            prefixStyle: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: hemoraInk,
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildRegistrationSection(),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 14),
          InfoBanner(
            message: _error!,
            color: hemoraRed,
            icon: Icons.error_outline,
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: FilledButton(
            onPressed: _busy ? null : _requestCode,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Recevoir mon code'),
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              onPressed: _busy ? null : _openSettings,
              child: const Text(
                'Configurer la connexion',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        const Text(
          'Vos informations de santé restent confidentielles : elles servent '
          'uniquement à organiser les dons et le suivi médical.',
          style: TextStyle(fontSize: 11, color: Color(0xFF9A8C85), height: 1.5),
        ),
      ],
    );
  }

  Widget _buildRegistrationSection() {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: hemoraLine),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _showRegistration,
          onExpansionChanged: (bool value) =>
              setState(() => _showRegistration = value),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          title: const Text(
            'Première inscription',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          subtitle: const Text(
            'À remplir seulement si vous n’avez pas encore de compte.',
            style: TextStyle(fontSize: 11, color: Color(0xFF8D7E77)),
          ),
          children: <Widget>[
            TextField(
              controller: _fullName,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nom complet',
                isDense: true,
              ),
            ),
            if (_role == 'client') ...<Widget>[
              const SizedBox(height: 12),
              const Text(
                'Groupe sanguin',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              BloodGroupSelector(
                group: _group,
                rh: _rh,
                enabled: !_busy,
                onGroupChanged: (String value) =>
                    setState(() => _group = value),
                onRhChanged: (String value) => setState(() => _rh = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _city,
                decoration: const InputDecoration(
                  labelText: 'Ville de résidence',
                  isDense: true,
                ),
                items: cityPresets
                    .map(
                      (CityPreset preset) => DropdownMenuItem<String>(
                        value: preset.name,
                        child: Text(preset.name),
                      ),
                    )
                    .toList(),
                onChanged: _busy
                    ? null
                    : (String? value) => setState(() => _city = value ?? _city),
              ),
              const SizedBox(height: 6),
              const Text(
                'Le groupe permet de vous alerter pour un don réellement '
                'compatible. Modifiable ensuite dans votre profil.',
                style: TextStyle(
                  fontSize: 10.5,
                  color: Color(0xFF9A8C85),
                  height: 1.4,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------- étape 2 : code ----------

  Widget _buildCodeStep() {
    return Column(
      key: const ValueKey<String>('code'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        TextButton.icon(
          onPressed: _busy ? null : _backToPhone,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: const Color(0xFF6F625D),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: const Text(
            'Modifier le numéro',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 10),
        const Text(
          'Vérification',
          style: TextStyle(
            fontSize: 27,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Code à 6 chiffres envoyé au $_shortPhone.',
          style: const TextStyle(
            fontSize: 13,
            color: Color(0xFF6F625D),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 22),
        _OtpField(
          controller: _code,
          focusNode: _codeFocus,
          enabled: !_busy,
          onSubmitted: (_) => _verifyCode(),
        ),
        if (_existingUser) ...<Widget>[
          const SizedBox(height: 10),
          Text(
            'Compte reconnu · ${_accountStatus.isEmpty ? 'actif' : _accountStatus}',
            style: const TextStyle(fontSize: 11.5, color: Color(0xFF5F6B5F)),
          ),
        ],
        if (_accountStatus == 'pending') ...<Widget>[
          const SizedBox(height: 10),
          const InfoBanner(
            message:
                'Ce compte attend la validation d’un hôpital. La connexion '
                'sera possible dès son activation.',
            color: hemoraAmber,
            icon: Icons.hourglass_top,
          ),
        ],
        if (_error != null) ...<Widget>[
          const SizedBox(height: 12),
          InfoBanner(
            message: _error!,
            color: hemoraRed,
            icon: Icons.error_outline,
          ),
        ],
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 54,
          child: FilledButton(
            onPressed: _busy ? null : _verifyCode,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              textStyle: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Vérifier et entrer'),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: _resendIn > 0
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Nouveau code possible dans $_resendIn s',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF8D7E77),
                    ),
                  ),
                )
              : TextButton(
                  onPressed: _busy ? null : _requestCode,
                  child: const Text('Renvoyer le code'),
                ),
        ),
      ],
    );
  }

}

// ---------- composants ----------

/// Panneau photographique de l'écran de connexion (et bandeau sur téléphone).
class _Hero extends StatelessWidget {
  const _Hero({required this.onSettings, this.height});

  final VoidCallback onSettings;
  final double? height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset(
            'assets/images/intro-don.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (_, _, _) => const ColoredBox(color: hemoraDeep),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0x99000000),
                  Color(0x33000000),
                  Color(0xE6000000),
                ],
                stops: <double>[0, 0.45, 1],
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 12, 26),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: hemoraRed,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'H',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: onSettings,
                        tooltip: 'Réglages',
                        icon: const Icon(
                          Icons.more_horiz,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  GestureDetector(
                    onLongPress: onSettings,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.28),
                        ),
                      ),
                      child: const Text(
                        'Hémora',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Le sang, plus près de ceux qui en ont besoin.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Donneurs, centres de santé et familles reliés par une seule '
                    'application, ville par ville.',
                    style: TextStyle(
                      color: Color(0xFFE3D3CF),
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Valeurs renvoyées par la feuille de réglages (null quand on annule).
class _ServerSettings {
  const _ServerSettings({
    required this.host,
    required this.port,
    required this.tls,
    required this.allowBadCertificate,
    this.replayIntro = false,
  });

  final String host;
  final String port;
  final bool tls;
  final bool allowBadCertificate;
  final bool replayIntro;
}

/// Feuille « Réglages » : hôte, port, chiffrement et reprise de la présentation.
///
/// Les contrôleurs de saisie appartiennent à cette feuille et sont libérés avec
/// elle. Les détruire depuis l'écran appelant juste après `pop` les faisait
/// utiliser pendant l'animation de fermeture (« A TextEditingController was used
/// after being disposed », puis l'assertion `_dependents.isEmpty`).
class _ServerSettingsSheet extends StatefulWidget {
  const _ServerSettingsSheet({
    required this.host,
    required this.port,
    required this.tls,
    required this.allowBadCertificate,
    required this.canReplayIntro,
  });

  final String host;
  final String port;
  final bool tls;
  final bool allowBadCertificate;
  final bool canReplayIntro;

  @override
  State<_ServerSettingsSheet> createState() => _ServerSettingsSheetState();
}

class _ServerSettingsSheetState extends State<_ServerSettingsSheet> {
  late final TextEditingController _host = TextEditingController(
    text: widget.host,
  );
  late final TextEditingController _port = TextEditingController(
    text: widget.port,
  );
  late bool _tls = widget.tls;
  late bool _allowBad = widget.allowBadCertificate;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  void _close({bool replayIntro = false}) {
    Navigator.of(context).pop(
      _ServerSettings(
        host: _host.text,
        port: _port.text,
        tls: _tls,
        allowBadCertificate: _allowBad,
        replayIntro: replayIntro,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        22,
        4,
        22,
        MediaQuery.viewInsetsOf(context).bottom + 22,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Réglages',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Réservé à l’installation et à l’équipe projet. L’adresse du '
              'centre n’est jamais demandée aux patients.',
              style: TextStyle(
                fontSize: 12,
                color: Color(0xFF7A6C66),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _host,
                    decoration: const InputDecoration(
                      labelText: 'Hôte',
                      hintText: '192.168.1.10',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _port,
                    keyboardType: TextInputType.number,
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Port',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Plusieurs appareils peuvent être connectés en même temps : '
              'sur le même réseau Wi-Fi, saisir l’adresse IP du PC affichée '
              'par le serveur au démarrage. « 127.0.0.1 » ne vaut que par USB '
              '(adb reverse).',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF8D7E77),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: _tls,
              onChanged: (bool value) => setState(() => _tls = value),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Chiffrement TLS',
                style: TextStyle(fontSize: 13.5),
              ),
              dense: true,
            ),
            SwitchListTile(
              value: _allowBad,
              onChanged: (bool value) => setState(() => _allowBad = value),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Accepter le certificat du serveur local',
                style: TextStyle(fontSize: 13.5),
              ),
              subtitle: const Text(
                'Nécessaire avec un certificat auto-signé.',
                style: TextStyle(fontSize: 11),
              ),
              dense: true,
            ),
            const Divider(height: 26),
            if (widget.canReplayIntro)
              ListTile(
                contentPadding: EdgeInsets.zero,
                onTap: () => _close(replayIntro: true),
                title: const Text(
                  'Revoir la présentation',
                  style: TextStyle(fontSize: 13.5),
                ),
                trailing: const Icon(Icons.chevron_right, size: 18),
              ),
            const Text(
              'Hémora 1.0 · don du sang et santé communautaire au Cameroun',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF8D7E77),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Annuler'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: _close,
                    child: const Text('Enregistrer'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Saisie du code de vérification reçu par SMS.
class _OtpField extends StatelessWidget {
  const _OtpField({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 6,
      autofillHints: const <String>[AutofillHints.oneTimeCode],
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.digitsOnly,
      ],
      style: const TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w800,
        letterSpacing: 7,
        color: hemoraDeep,
      ),
      decoration: const InputDecoration(
        counterText: '',
        hintText: '• • • • • •',
        hintStyle: TextStyle(
          fontSize: 18,
          letterSpacing: 4,
          color: Color(0xFFB9ACA6),
        ),
      ),
      onSubmitted: onSubmitted,
    );
  }
}

