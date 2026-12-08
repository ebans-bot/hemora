// Outils du personnel hospitalier : QR, abonnés, campagnes, alertes, dons, etc.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../state/session.dart';
import 'hospital_accounts.dart';
import 'hospital_appointments.dart';
import 'hospital_campaigns.dart';
import 'hospital_content.dart';
import 'hospital_donations.dart';
import 'hospital_qr.dart';
import 'hospital_subscribers.dart';
import 'hospital_vaccinations.dart';
import '../shared/profile_screen.dart';

class HospitalToolsScreen extends StatelessWidget {
  const HospitalToolsScreen({super.key, required this.session});

  final SessionController session;

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final tools = <_ToolItem>[
      _ToolItem(
        title: 'QR du centre',
        subtitle: 'Afficher ou renouveler le jeton d’abonnement.',
        icon: Icons.qr_code_2,
        color: hemoraRed,
        builder: () => HospitalQRScreen(session: session),
      ),
      _ToolItem(
        title: 'Donneurs abonnés',
        subtitle: 'Consulter les donneurs rattachés au centre.',
        icon: Icons.people_outline,
        color: hemoraBlue,
        builder: () => HospitalSubscribersScreen(session: session),
      ),
      _ToolItem(
        title: 'Campagnes',
        subtitle: 'Créer une collecte, un dépistage ou une sensibilisation.',
        icon: Icons.campaign_outlined,
        color: hemoraGreen,
        builder: () => HospitalCampaignsScreen(session: session),
      ),
      _ToolItem(
        title: 'Contenu & épidémies',
        subtitle:
            'Publier les quiz et formations, valider les alertes sanitaires.',
        icon: Icons.auto_stories_outlined,
        color: hemoraAmber,
        builder: () => HospitalContentScreen(session: session),
      ),
      _ToolItem(
        title: 'Rendez-vous',
        subtitle: 'Accueillir, clôturer ou signaler un absent.',
        icon: Icons.event_outlined,
        color: hemoraBlue,
        builder: () => HospitalAppointmentsScreen(session: session),
      ),
      _ToolItem(
        title: 'Dons et analyses',
        subtitle: 'Enregistrer un don et saisir les résultats de dépistage.',
        icon: Icons.science_outlined,
        color: hemoraRed,
        builder: () => HospitalDonationsScreen(session: session),
      ),
      _ToolItem(
        title: 'Comptes à valider',
        subtitle: 'Valider un compte hôpital ou un abonnement en attente.',
        icon: Icons.verified_user_outlined,
        color: hemoraGreen,
        builder: () => HospitalAccountsScreen(session: session),
      ),
      _ToolItem(
        title: 'Carnets mère-enfant',
        subtitle: 'Consulter et compléter un carnet de vaccination.',
        icon: Icons.vaccines_outlined,
        color: const Color(0xFF00695C),
        builder: () => HospitalVaccinationsScreen(session: session),
      ),
      _ToolItem(
        title: 'Mon profil',
        subtitle: 'Modifier le nom affiché et le mot de passe des analyses.',
        icon: Icons.person_outline,
        color: hemoraBlue,
        builder: () => ProfileScreen(session: session),
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: <Widget>[
        HeroHeader(
          title: 'Outils du centre',
          subtitle:
              session.hospital?.name ??
              'Gestion des donneurs, des campagnes et des résultats.',
          icon: Icons.widgets_outlined,
        ),
        const SizedBox(height: 12),
        ...tools.map(
          (_ToolItem tool) => Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: AppCard(
              onTap: () => _open(context, tool.builder()),
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: tool.color.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(tool.icon, color: tool.color, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          tool.title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tool.subtitle,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF7A6C66),
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Color(0xFFB3A7A0)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolItem {
  const _ToolItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.builder,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final Widget Function() builder;
}
