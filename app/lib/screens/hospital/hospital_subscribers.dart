// Donneurs abonnés au centre hospitalier (via le QR code du centre).

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';

class HospitalSubscribersScreen extends StatefulWidget {
  const HospitalSubscribersScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<HospitalSubscribersScreen> createState() =>
      _HospitalSubscribersScreenState();
}

class _HospitalSubscribersScreenState extends State<HospitalSubscribersScreen> {
  final TextEditingController _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<List<DonorProfile>> _load() async {
    final data = await widget.session.api('staff_subscribers');
    final donors = asMapList(data['donors'])
        .map(DonorProfile.fromJson)
        .toList();
    donors.sort(
      (DonorProfile a, DonorProfile b) =>
          (a.fullName.isEmpty ? a.userId : a.fullName).toLowerCase().compareTo(
            (b.fullName.isEmpty ? b.userId : b.fullName).toLowerCase(),
          ),
    );
    return donors;
  }

  Future<void> _showDonor(DonorProfile donor) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: Row(
            children: <Widget>[
              BloodBadge(group: donor.bloodGroup, rh: donor.rh, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  donor.fullName.isEmpty ? 'Donneur' : donor.fullName,
                  style: const TextStyle(fontSize: 17),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                InfoRow(
                  label: 'Téléphone',
                  value: donor.phone,
                  icon: Icons.phone_outlined,
                ),
                InfoRow(
                  label: 'Ville',
                  value: donor.city,
                  icon: Icons.place_outlined,
                ),
                InfoRow(
                  label: 'Groupe',
                  value: donor.group,
                  icon: Icons.bloodtype_outlined,
                ),
                InfoRow(
                  label: 'Dons',
                  value: '${donor.totalDonations}',
                  icon: Icons.volunteer_activism_outlined,
                ),
                InfoRow(
                  label: 'Dernier don',
                  value: frDate(donor.lastDonationAt),
                  icon: Icons.history,
                ),
                InfoRow(
                  label: 'Éligibilité',
                  value: donor.isEligible
                      ? 'Éligible dès maintenant'
                      : 'À partir du ${frDate(donor.eligibleAt)}',
                  icon: Icons.event_available_outlined,
                ),
                InfoRow(
                  label: 'Inscription',
                  value: donor.validatedByQR
                      ? 'Validée par QR code'
                      : 'Ajoutée manuellement',
                  icon: Icons.qr_code_2,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    StatusChip(
                      label: donor.available ? 'Disponible' : 'Indisponible',
                      color: donor.available
                          ? hemoraGreen
                          : const Color(0xFF6B5F5A),
                      icon: donor.available
                          ? Icons.check_circle_outline
                          : Icons.pause_circle_outline,
                    ),
                    StatusChip(
                      label: donor.isEligible ? 'Éligible' : 'Délai en cours',
                      color: donor.isEligible ? hemoraBlue : hemoraAmber,
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Donneurs abonnés')),
      body: AsyncSection<List<DonorProfile>>(
        session: widget.session,
        loader: _load,
        builder:
            (
              BuildContext context,
              List<DonorProfile> donors,
              Future<void> Function() refresh,
            ) {
              final query = _search.text.trim().toLowerCase();
              final filtered = query.isEmpty
                  ? donors
                  : donors.where((DonorProfile donor) {
                      final haystack = <String>[
                        donor.fullName,
                        donor.phone,
                        donor.city,
                        donor.group,
                      ].join(' ').toLowerCase();
                      return haystack.contains(query);
                    }).toList();
              final available = donors
                  .where((DonorProfile d) => d.available)
                  .length;
              final eligible = donors
                  .where((DonorProfile d) => d.isEligible)
                  .length;

              return RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: <Widget>[
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Rechercher un nom, une ville, un groupe…',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: StatCard(
                            value: '${donors.length}',
                            label: 'Abonnés',
                            color: hemoraBlue,
                            icon: Icons.people_outline,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: StatCard(
                            value: '$available',
                            label: 'Disponibles',
                            color: hemoraGreen,
                            icon: Icons.check_circle_outline,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: StatCard(
                            value: '$eligible',
                            label: 'Éligibles',
                            color: hemoraRed,
                            icon: Icons.bloodtype_outlined,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (donors.isEmpty)
                      const EmptyState(
                        icon: Icons.qr_code_2,
                        title: 'Aucun donneur abonné',
                        message: 'Affichez le QR code du centre pour permettre aux donneurs de s’abonner.',
                      )
                    else if (filtered.isEmpty)
                      const EmptyState(
                        icon: Icons.search_off,
                        title: 'Aucun résultat',
                        message: 'Essayez un autre nom, une autre ville ou un groupe.',
                      )
                    else
                      ...filtered.map(
                        (DonorProfile donor) => Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: AppCard(
                            onTap: () => _showDonor(donor),
                            child: Row(
                              children: <Widget>[
                                BloodBadge(
                                  group: donor.bloodGroup,
                                  rh: donor.rh,
                                  size: 44,
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        donor.fullName.isEmpty
                                            ? donor.userId
                                            : donor.fullName,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${donor.city.isEmpty ? 'Ville non précisée' : donor.city} · '
                                        '${donor.totalDonations} don(s) · '
                                        '${donor.phone}',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: Color(0xFF7A6C66),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                StatusChip(
                                  label: donor.isEligible
                                      ? 'Éligible'
                                      : 'Délai',
                                  color: donor.isEligible
                                      ? hemoraGreen
                                      : hemoraAmber,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
      ),
    );
  }
}
