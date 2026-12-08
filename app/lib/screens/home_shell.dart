// Coquille principale de l'application : navigation par rôle et notifications.
//
// Deux acteurs seulement (docs/modifications-v2.md, D1) : le client et
// l'hôpital. Chacun dispose de cinq onglets ; les écrans secondaires de la
// carte D6 s'ouvrent depuis l'accueil ou depuis les outils du centre.
//
// La coquille fournit une barre supérieure unique (titre de l'onglet, état de
// connexion, notifications) afin que les écrans embarqués n'aient pas à gérer
// leur propre Scaffold. Sur grand écran, un rail latéral remplace la barre du
// bas et la barre supérieure.

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/client.dart';
import '../core/protocol.dart' hide asMap, asMapList;
import '../core/theme.dart';
import '../core/ui.dart';
import '../models/protocol_helpers.dart';
import '../state/session.dart';
import 'client/client_children.dart';
import 'client/client_home.dart';
import 'client/client_propose.dart';
import 'client/client_results.dart';
import 'hospital/hospital_dashboard.dart';
import 'hospital/hospital_proposals.dart';
import 'hospital/hospital_requests.dart';
import 'hospital/hospital_stock.dart';
import 'hospital/hospital_tools.dart';
import 'shared/notifications_screen.dart';
import 'shared/profile_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.session});

  final SessionController session;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  StreamSubscription<ServerEvent>? _noticeSubscription;

  SessionController get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _noticeSubscription = _session.notices.listen(_onNotice);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _session.refreshUnread();
    });
  }

  @override
  void dispose() {
    _noticeSubscription?.cancel();
    super.dispose();
  }

  // ---------- configuration par rôle ----------

  /// Sous-titre de la barre : la personne connectée, jamais l'adresse du
  /// serveur ni un identifiant technique.
  String get _subtitle {
    final String name = _session.user?.fullName.trim() ?? '';
    if (name.isNotEmpty) return name;
    return (_session.user?.isHospital ?? false) ? 'Centre de santé' : 'Client';
  }

  List<_Tab> get _tabs {
    if (_session.user?.isHospital ?? false) {
      return <_Tab>[
        _Tab(
          label: 'Tableau de bord',
          shortLabel: 'Tableau',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard,
          builder: () => HospitalDashboardScreen(session: _session),
        ),
        _Tab(
          label: 'Propositions',
          shortLabel: 'Propo.',
          icon: Icons.mark_email_unread_outlined,
          selectedIcon: Icons.mark_email_unread,
          builder: () => HospitalProposalsScreen(session: _session),
        ),
        _Tab(
          label: 'Demandes',
          icon: Icons.bloodtype_outlined,
          selectedIcon: Icons.bloodtype,
          builder: () => HospitalRequestsScreen(session: _session),
        ),
        _Tab(
          label: 'Stock',
          icon: Icons.inventory_2_outlined,
          selectedIcon: Icons.inventory_2,
          builder: () => HospitalStockScreen(session: _session),
        ),
        _Tab(
          label: 'Outils',
          icon: Icons.widgets_outlined,
          selectedIcon: Icons.widgets,
          builder: () => HospitalToolsScreen(session: _session),
        ),
      ];
    }
    // Espace client : accueil, propositions, dons/analyses, enfants, profil.
    return <_Tab>[
      _Tab(
        label: 'Accueil',
        icon: Icons.home_outlined,
        selectedIcon: Icons.home,
        builder: () => ClientHomeScreen(session: _session),
      ),
      _Tab(
        label: 'Proposer',
        icon: Icons.send_outlined,
        selectedIcon: Icons.send,
        builder: () => ClientProposeScreen(session: _session),
      ),
      _Tab(
        label: 'Mes dons & analyses',
        shortLabel: 'Mes dons',
        icon: Icons.water_drop_outlined,
        selectedIcon: Icons.water_drop,
        builder: () => ClientResultsScreen(session: _session),
      ),
      _Tab(
        label: 'Enfants & vaccins',
        shortLabel: 'Enfants',
        icon: Icons.child_care_outlined,
        selectedIcon: Icons.child_care,
        builder: () => ClientChildrenScreen(session: _session, embedded: true),
      ),
      _Tab(
        label: 'Mon profil',
        shortLabel: 'Profil',
        icon: Icons.person_outline,
        selectedIcon: Icons.person,
        builder: () => ProfileScreen(session: _session, embedded: true),
      ),
    ];
  }

  // ---------- notifications ----------

  void _onNotice(ServerEvent event) {
    // Le compteur vient du serveur : on le relit à chaque événement pour
    // rester juste quand une notification arrive (ou est retirée).
    unawaited(_session.refreshUnread());
    final text = _noticeText(event);
    if (text == null || !mounted) return;
    showAppMessage(context, text);
  }

  /// Transforme un événement serveur en message lisible.
  String? _noticeText(ServerEvent event) {
    switch (event.event) {
      case 'alert_offer':
        final request = asMap(event.data['request']);
        final distance = event.data['distance_km'];
        final group = str(request['blood_group']) + str(request['rh']);
        final suffix = distance is num
            ? ' à ${distance.toStringAsFixed(1)} km'
            : '';
        return 'Nouvelle demande $group$suffix. Consultez votre accueil.';
      case 'alert_cancelled':
        final reason = str(event.data['reason']);
        return reason.isEmpty
            ? 'Une alerte de don a été annulée.'
            : 'Alerte annulée : $reason';
      case 'request_status':
        final request = asMap(event.data['request']);
        final group = str(request['blood_group']) + str(request['rh']);
        return 'Demande $group : ${requestStatusLabel(str(request['status']))}.';
      case 'epidemic_alert':
        final alert = asMap(event.data['alert']);
        final title = str(alert['title']);
        return title.isEmpty
            ? 'Nouvelle alerte sanitaire publiée.'
            : 'Alerte sanitaire : $title';
      case 'stock_update':
        final item = asMap(event.data['item']);
        final group = str(item['blood_group']) + str(item['rh']);
        final units = item['units'] is num ? (item['units'] as num).toInt() : 0;
        return 'Stock $group mis à jour : $units poche(s).';
      case 'notification':
        final notification = asMap(event.data['notification']);
        final title = str(notification['title']);
        final body = str(notification['body']);
        if (title.isEmpty && body.isEmpty) return null;
        if (body.isEmpty) return title;
        return '$title · $body';
      default:
        return null;
    }
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(session: _session),
      ),
    );
    if (mounted) await _session.refreshUnread();
  }

  // ---------- rendu ----------

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _session,
      builder: (BuildContext context, Widget? child) {
        final tabs = _tabs;
        final index = _index.clamp(0, tabs.length - 1);
        if (index != _index) {
          _index = index;
        }
        final tab = tabs[index];
        final double width = MediaQuery.sizeOf(context).width;
        final bool rail = width >= railBreakpoint;
        final Widget content = AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: KeyedSubtree(
            key: ValueKey<String>(tab.label),
            child: tab.builder(),
          ),
        );
        return Scaffold(
          appBar: rail ? null : _topBar(tab),
          body: rail
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _rail(tabs, index, extended: width >= 1320),
                    const VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: hemoraLine,
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: maxContentWidth,
                          ),
                          child: content,
                        ),
                      ),
                    ),
                  ],
                )
              : content,
          bottomNavigationBar: rail ? null : _bottomBar(tabs, index),
        );
      },
    );
  }

  PreferredSizeWidget _topBar(_Tab tab) {
    return AppBar(
      titleSpacing: 16,
      title: Row(
        children: <Widget>[
          _brandMark(),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  tab.label,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: hemoraInk,
                  ),
                ),
                Text(
                  _subtitle,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF8D7E77),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: <Widget>[
        Tooltip(
          message: _session.connection.label,
          child: Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _connectionColor,
            ),
          ),
        ),
        // Le badge entoure l'icône (24 px), pas le bouton (48 px) : sinon le
        // chiffre flotte loin de la cloche, dans le coin de la zone tactile.
        IconButton(
          tooltip: 'Notifications',
          onPressed: _openNotifications,
          icon: Badge.count(
            count: _session.unreadNotifications,
            isLabelVisible: _session.unreadNotifications > 0,
            backgroundColor: hemoraRed,
            child: const Icon(Icons.notifications_none),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _bottomBar(List<_Tab> tabs, int index) {
    return NavigationBarTheme(
      data: NavigationBarThemeData(
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith<TextStyle?>(
          (Set<WidgetState> states) {
            final bool selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 11,
              height: 1.2,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? hemoraRed : const Color(0xFF5B6470),
            );
          },
        ),
      ),
      child: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (int value) => setState(() => _index = value),
        destinations: tabs
            .map(
              (_Tab tab) => NavigationDestination(
                icon: Icon(tab.icon),
                selectedIcon: Icon(tab.selectedIcon),
                tooltip: tab.label,
                label: tab.navigationLabel,
              ),
            )
            .toList(),
      ),
    );
  }

  /// Rail latéral des grands écrans : marque en haut, onglets alignés sous
  /// elle, état de connexion et notifications ancrés en bas.
  ///
  /// Chaque onglet garde son libellé écrit, dans les deux largeurs : icône et
  /// texte côte à côte quand la place le permet, texte sous l'icône sinon.
  Widget _rail(List<_Tab> tabs, int index, {required bool extended}) {
    return Container(
      width: extended ? 232 : 96,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.fromLTRB(extended ? 20 : 0, 18, 16, 14),
            child: extended
                ? Row(
                    children: <Widget>[
                      _brandMark(),
                      const SizedBox(width: 10),
                      const Text(
                        'Hémora',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: hemoraInk,
                        ),
                      ),
                    ],
                  )
                : Center(child: _brandMark()),
          ),
          const Divider(height: 1, thickness: 1, color: hemoraLine),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
              children: <Widget>[
                for (int i = 0; i < tabs.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: _railItem(
                      tabs[i],
                      selected: i == index,
                      extended: extended,
                      onTap: () => setState(() => _index = i),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 1, color: hemoraLine),
          Padding(
            padding: EdgeInsets.fromLTRB(
              extended ? 16 : 0,
              12,
              extended ? 12 : 0,
              14,
            ),
            child: extended
                ? Row(
                    children: <Widget>[
                      _connectionDot(),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _session.connection.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF5B6470),
                          ),
                        ),
                      ),
                      _notificationButton(),
                    ],
                  )
                : Column(
                    children: <Widget>[
                      _connectionDot(),
                      const SizedBox(height: 6),
                      _notificationButton(),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _railItem(
    _Tab tab, {
    required bool selected,
    required bool extended,
    required VoidCallback onTap,
  }) {
    final Color color = selected ? hemoraRed : const Color(0xFF5B6470);
    final IconData icon = selected ? tab.selectedIcon : tab.icon;
    return Tooltip(
      message: tab.label,
      waitDuration: const Duration(milliseconds: 500),
      child: Material(
        color: selected
            ? hemoraRed.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: extended ? 12 : 4,
              vertical: 10,
            ),
            child: extended
                ? Row(
                    children: <Widget>[
                      Icon(icon, size: 20, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          tab.navigationLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: <Widget>[
                      Icon(icon, size: 21, color: color),
                      const SizedBox(height: 4),
                      Text(
                        tab.navigationLabel,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.1,
                          fontWeight: selected
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: color,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _connectionDot() {
    return Tooltip(
      message: _session.connection.label,
      child: Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _connectionColor,
        ),
      ),
    );
  }

  Widget _notificationButton() {
    return IconButton(
      tooltip: 'Notifications',
      onPressed: _openNotifications,
      icon: Badge.count(
        count: _session.unreadNotifications,
        isLabelVisible: _session.unreadNotifications > 0,
        backgroundColor: hemoraRed,
        child: const Icon(Icons.notifications_none),
      ),
    );
  }

  Widget _brandMark() {
    return Container(
      width: 30,
      height: 30,
      decoration: const BoxDecoration(color: hemoraRed, shape: BoxShape.circle),
      child: const Icon(Icons.favorite, color: Colors.white, size: 17),
    );
  }

  Color get _connectionColor {
    if (_session.connection == ClientState.connected) return hemoraGreen;
    if (_session.connection == ClientState.connecting ||
        _session.connection == ClientState.reconnecting) {
      return hemoraAmber;
    }
    return hemoraRed;
  }
}

class _Tab {
  const _Tab({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
    this.shortLabel,
  });

  /// Titre complet, affiché dans la barre supérieure.
  final String label;

  /// Libellé court de la barre de navigation (2 à 8 caractères) : au-delà, la
  /// police de l'onglet est tronquée par un « … » sur les petits téléphones.
  final String? shortLabel;

  final IconData icon;
  final IconData selectedIcon;
  final Widget Function() builder;

  String get navigationLabel => shortLabel ?? label;
}
