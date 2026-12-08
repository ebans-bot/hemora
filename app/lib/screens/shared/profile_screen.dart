// Profil de l'utilisateur : identité, particularités du rôle et déconnexion.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../../widgets/pickers.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.session,
    this.embedded = false,
  });

  final SessionController session;
  final bool embedded;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  int _reloadToken = 0;

  Future<ProfileData> _load() async {
    final data = await widget.session.api('profile_get');
    final profile = ProfileData.fromJson(data);
    widget.session.user = profile.user;
    widget.session.donor = profile.donor;
    widget.session.hospital = profile.hospital;
    return profile;
  }

  Future<void> _edit(ProfileData profile) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) =>
          _ProfileEditDialog(session: widget.session, profile: profile),
    );
    if (!mounted || changed != true) return;
    await widget.session.refreshProfile();
    if (!mounted) return;
    showAppMessage(context, 'Profil mis à jour.');
    setState(() => _reloadToken++);
  }

  Future<void> _logout() async {
    final ok = await confirmAction(
      context,
      title: 'Se déconnecter',
      message: 'Vous devrez saisir un nouveau code SMS pour revenir sur votre espace.',
      confirmLabel: 'Se déconnecter',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await widget.session.logout();
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'active':
        return 'Compte actif';
      case 'pending':
        return 'En attente de validation';
      case 'rejected':
        return 'Compte rejeté';
      default:
        return status.isEmpty ? 'Statut inconnu' : status;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'active':
        return hemoraGreen;
      case 'pending':
        return hemoraAmber;
      case 'rejected':
        return hemoraRed;
      default:
        return const Color(0xFF6B5F5A);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = AsyncSection<ProfileData>(
      key: ValueKey<int>(_reloadToken),
      session: widget.session,
      loader: _load,
      builder:
          (
            BuildContext context,
            ProfileData profile,
            Future<void> Function() refresh,
          ) {
            final user = profile.user;
            final donor = profile.donor;
            final hospital = profile.hospital;
            final initials = user.fullName.trim().isEmpty
                ? '?'
                : user.fullName
                      .trim()
                      .split(RegExp(r'\s+'))
                      .take(2)
                      .map(
                        (String part) =>
                            part.isEmpty ? '' : part[0].toUpperCase(),
                      )
                      .join();

            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  // Sans barre du haut (rail des grands écrans), l'onglet garde
                  // son titre ici.
                  if (widget.embedded) ...<Widget>[
                    HeroHeader(
                      title: 'Mon profil',
                      subtitle:
                          'Identité, particularités du rôle et déconnexion.',
                      icon: Icons.person_outline,
                    ),
                    const SizedBox(height: 12),
                  ],
                  AppCard(
                    child: Row(
                      children: <Widget>[
                        CircleAvatar(
                          radius: 27,
                          backgroundColor: hemoraRed.withValues(alpha: 0.12),
                          child: Text(
                            initials,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: hemoraRed,
                            ),
                          ),
                        ),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                user.fullName.isEmpty
                                    ? 'Utilisateur Hémora'
                                    : user.fullName,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                user.phone,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF7A6C66),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: <Widget>[
                                  StatusChip(
                                    label: roleLabel(user.role),
                                    color: hemoraBlue,
                                    icon: Icons.badge_outlined,
                                  ),
                                  StatusChip(
                                    label: _statusLabel(user.status),
                                    color: _statusColor(user.status),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _edit(profile),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Modifier'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _logout,
                          icon: const Icon(Icons.logout, size: 18),
                          label: const Text('Déconnexion'),
                        ),
                      ),
                    ],
                  ),
                  if (donor != null) ...<Widget>[
                    const SectionHeader(
                      title: 'Profil de donneur',
                      subtitle:
                          'Ces informations guident les alertes du moteur.',
                    ),
                    AppCard(
                      child: Column(
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              BloodBadge(
                                group: donor.bloodGroup,
                                rh: donor.rh,
                                size: 46,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      donor.group,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      donor.isEligible
                                          ? 'Éligible au don dès maintenant'
                                          : 'Prochain don à partir du ${frDate(donor.eligibleAt)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF7A6C66),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              StatusChip(
                                label: donor.available
                                    ? 'Disponible'
                                    : 'En pause',
                                color: donor.available
                                    ? hemoraGreen
                                    : const Color(0xFF6B5F5A),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          InfoRow(
                            label: 'Dons enregistrés',
                            value: '${donor.totalDonations}',
                            icon: Icons.volunteer_activism_outlined,
                          ),
                          InfoRow(
                            label: 'Dernier don',
                            value: frDate(donor.lastDonationAt),
                            icon: Icons.history,
                          ),
                          InfoRow(
                            label: 'Ville',
                            value: donor.city.isEmpty
                                ? 'Non précisée'
                                : donor.city,
                            icon: Icons.place_outlined,
                          ),
                          InfoRow(
                            label: 'Poids',
                            value: donor.weightKg > 0
                                ? '${donor.weightKg.toStringAsFixed(0)} kg'
                                : 'Non précisé',
                            icon: Icons.monitor_weight_outlined,
                          ),
                          InfoRow(
                            label: 'Date de naissance',
                            value: frDate(donor.birthDate),
                            icon: Icons.cake_outlined,
                          ),
                          InfoRow(
                            label: 'Centre préféré',
                            value: donor.preferredCenter.isEmpty
                                ? 'Aucun'
                                : donor.preferredCenter,
                            icon: Icons.favorite_outline,
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (hospital != null) ...<Widget>[
                    const SectionHeader(
                      title: 'Centre de rattachement',
                      subtitle:
                          'Informations visibles par les donneurs abonnés.',
                    ),
                    AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            hospital.name,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${hospital.city} · ${hospital.address}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF7A6C66),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: <Widget>[
                              StatusChip(
                                label: hospital.validated
                                    ? 'Centre validé'
                                    : 'En attente de validation',
                                color: hospital.validated
                                    ? hemoraGreen
                                    : hemoraAmber,
                                icon: Icons.verified_outlined,
                              ),
                              StatusChip(
                                label: hospital.openHours.isEmpty
                                    ? 'Horaires non précisés'
                                    : hospital.openHours,
                                color: hemoraBlue,
                                icon: Icons.schedule,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          InfoRow(
                            label: 'Téléphone',
                            value: hospital.phone,
                            icon: Icons.phone_outlined,
                          ),
                          if (hospital.specialties.isNotEmpty)
                            InfoRow(
                              label: 'Spécialités',
                              value: hospital.specialties.join(', '),
                              icon: Icons.medical_services_outlined,
                            ),
                          if (hospital.programs.isNotEmpty)
                            InfoRow(
                              label: 'Programmes',
                              value: hospital.programs.join(', '),
                              icon: Icons.local_hospital_outlined,
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (profile.subscriptions.isNotEmpty) ...<Widget>[
                    const SectionHeader(
                      title: 'Centres suivis',
                      subtitle:
                          'Vous recevez leurs campagnes et alertes de stock.',
                    ),
                    AppCard(
                      child: Column(
                        children: profile.subscriptions
                            .map(
                              (Subscription subscription) => InfoRow(
                                label: subscription.hospital,
                                value:
                                    'Depuis le ${frShortDate(subscription.createdAt)}',
                                icon: Icons.qr_code_2,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                  if (profile.attestations.isNotEmpty) ...<Widget>[
                    const SectionHeader(
                      title: 'Attestations',
                      subtitle: 'Formations validées dans Hémora.',
                    ),
                    ...profile.attestations.map(
                      (Attestation attestation) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(
                                Icons.workspace_premium_outlined,
                                color: hemoraAmber,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      attestation.training,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'Réf. ${attestation.reference} · '
                                      '${frShortDate(attestation.issuedAt)}',
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: Color(0xFF7A6C66),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (profile.children.isNotEmpty) ...<Widget>[
                    const SectionHeader(
                      title: 'Enfants rattachés',
                      subtitle:
                          'Carnets de vaccination accessibles aux centres.',
                    ),
                    AppCard(
                      child: Column(
                        children: profile.children
                            .map(
                              (Child child) => InfoRow(
                                label: child.fullName,
                                value: child.ageLabel,
                                icon: Icons.child_care_outlined,
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                  const SectionHeader(
                    title: 'À propos',
                    subtitle: 'Hémora · don du sang et santé communautaire.',
                  ),
                  const AppCard(
                    child: Column(
                      children: <Widget>[
                        InfoRow(
                          label: 'Application',
                          value: 'Hémora 1.0',
                          icon: Icons.favorite_outline,
                        ),
                        InfoRow(
                          label: 'Pays',
                          value: 'Cameroun',
                          icon: Icons.flag_outlined,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
    );
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Mon profil')),
      body: content,
    );
  }
}

class _ProfileEditDialog extends StatefulWidget {
  const _ProfileEditDialog({required this.session, required this.profile});

  final SessionController session;
  final ProfileData profile;

  @override
  State<_ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends State<_ProfileEditDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _weight = TextEditingController();
  final TextEditingController _center = TextEditingController();

  late String _city;
  late String _group;
  late String _rh;
  bool _busy = false;
  String? _error;

  bool get _isClient => widget.profile.user.isClient;

  @override
  void initState() {
    super.initState();
    final donor = widget.profile.donor;
    _name.text = widget.profile.user.fullName;
    _weight.text = donor == null || donor.weightKg <= 0
        ? ''
        : donor.weightKg.toStringAsFixed(0);
    _center.text = donor?.preferredCenter ?? '';
    _city = donor == null || donor.city.isEmpty ? 'Yaoundé' : donor.city;
    _group = donor == null || donor.bloodGroup.isEmpty ? 'O' : donor.bloodGroup;
    _rh = donor == null || donor.rh.isEmpty ? '+' : donor.rh;
    if (!cityPresets.any((CityPreset preset) => preset.name == _city)) {
      _city = 'Yaoundé';
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _weight.dispose();
    _center.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Le nom ne peut pas être vide.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final payload = <String, dynamic>{'full_name': _name.text.trim()};
      if (_isClient) {
        payload['city'] = _city;
        payload['blood_group'] = _group;
        payload['rh'] = _rh;
        payload['preferred_center'] = _center.text.trim();
        final weight = double.tryParse(
          _weight.text.trim().replaceAll(',', '.'),
        );
        if (weight != null && weight > 0) payload['weight_kg'] = weight;
      }
      await widget.session.api('profile_update', payload);
      if (!mounted) return;
      Navigator.pop(context, true);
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
    return AlertDialog(
      title: const Row(
        children: <Widget>[
          Icon(Icons.edit_outlined, color: hemoraRed),
          SizedBox(width: 10),
          Expanded(child: Text('Modifier mon profil')),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextField(
                controller: _name,
                enabled: !_busy,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nom complet',
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              if (_isClient) ...<Widget>[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _city,
                  decoration: const InputDecoration(
                    labelText: 'Ville',
                    prefixIcon: Icon(Icons.place_outlined),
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
                      : (String? value) =>
                            setState(() => _city = value ?? _city),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Groupe sanguin',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF6B5F5A),
                  ),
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
                TextField(
                  controller: _weight,
                  enabled: !_busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Poids (kg)',
                    prefixIcon: Icon(Icons.monitor_weight_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _center,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Centre préféré (facultatif)',
                    hintText: 'Ex. CHU de Yaoundé',
                    prefixIcon: Icon(Icons.local_hospital_outlined),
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
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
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
              : const Icon(Icons.save_outlined),
          label: Text(_busy ? 'Enregistrement…' : 'Enregistrer'),
        ),
      ],
    );
  }
}
