// Validation des comptes : activer un membre du personnel ou un coursier.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

class HospitalAccountsScreen extends StatefulWidget {
  const HospitalAccountsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalAccountsScreen> createState() => _HospitalAccountsScreenState();
}

class _HospitalAccountsScreenState extends State<HospitalAccountsScreen> {
  final TextEditingController _phone = TextEditingController();
  final TextEditingController _position = TextEditingController(
    text: 'Personnel de santé',
  );

  bool _active = true;
  bool _busy = false;
  String? _error;
  AppUser? _validated;

  @override
  void dispose() {
    _phone.dispose();
    _position.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = _phone.text.trim();
    if (phone.isEmpty) {
      setState(() => _error = 'Saisissez le numéro de téléphone du compte.');
      return;
    }
    if (_active && _position.text.trim().isEmpty) {
      setState(() => _error = 'Précisez la fonction du membre du personnel.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.session.api(
        'account_validate',
        <String, dynamic>{
          'phone': phone,
          'active': _active,
          if (_active) 'position': _position.text.trim(),
        },
      );
      final user = AppUser.fromJson(asMap(data['user']));
      if (!mounted) return;
      setState(() {
        _busy = false;
        _validated = user;
        _phone.clear();
      });
      showAppMessage(
        context,
        _active
            ? 'Compte de ${user.fullName.isEmpty ? user.phone : user.fullName} activé.'
            : 'Compte rejeté.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Comptes à valider')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: <Widget>[
          HeroHeader(
            title: 'Validation des comptes',
            subtitle: widget.session.hospital?.name ?? 'Activez les professionnels et les coursiers rattachés au centre.',
            icon: Icons.verified_user_outlined,
          ),
          const SizedBox(height: 12),
          const InfoBanner(
            message:
                'Un compte créé sans QR code doit être validé par un membre du personnel '
                'avant de pouvoir se connecter. Les coursiers sont activés immédiatement ; '
                'un membre du personnel est rattaché au centre.',
            color: hemoraBlue,
            icon: Icons.info_outline,
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Téléphone du compte',
                    hintText: '6 90 00 00 00',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _active,
                  onChanged: _busy
                      ? null
                      : (bool value) => setState(() => _active = value),
                  title: Text(
                    _active ? 'Activer le compte' : 'Rejeter le compte',
                    style: const TextStyle(fontSize: 13.5),
                  ),
                  subtitle: Text(
                    _active
                        ? 'Le titulaire pourra se connecter et utiliser son espace.'
                        : 'Le compte restera bloqué et ne pourra pas se connecter.',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                ),
                if (_active) ...<Widget>[
                  const SizedBox(height: 4),
                  TextField(
                    controller: _position,
                    enabled: !_busy,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Fonction (personnel du centre)',
                      hintText: 'Infirmière, technicien de laboratoire…',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                  ),
                ],
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 10),
                  InfoBanner(
                    message: _error!,
                    color: hemoraRed,
                    icon: Icons.error_outline,
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _busy ? null : _submit,
                  icon: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.verified_user_outlined),
                  label: Text(_busy ? 'Traitement…' : 'Valider le compte'),
                ),
              ],
            ),
          ),
          if (_validated != null) ...<Widget>[
            const SectionHeader(title: 'Dernier compte traité'),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: hemoraGreen.withValues(alpha: 0.12),
                        child: const Icon(
                          Icons.person_outline,
                          color: hemoraGreen,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              _validated!.fullName.isEmpty
                                  ? _validated!.id
                                  : _validated!.fullName,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              _validated!.phone,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF7A6C66),
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusChip(
                        label: _validated!.status == 'active'
                            ? 'Actif'
                            : 'Rejeté',
                        color: _validated!.status == 'active'
                            ? hemoraGreen
                            : hemoraRed,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  InfoRow(
                    label: 'Rôle',
                    value: roleLabel(_validated!.role),
                    icon: Icons.badge_outlined,
                  ),
                  InfoRow(
                    label: 'Identifiant',
                    value: _validated!.id,
                    icon: Icons.fingerprint,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
