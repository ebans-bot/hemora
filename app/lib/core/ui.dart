// Composants d'interface partagés et libellés français.

import 'package:flutter/material.dart';

import '../state/session.dart';
import 'protocol.dart';
import 'theme.dart';

// ---------- formats ----------

const List<String> _months = <String>[
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

String twoDigits(int value) => value.toString().padLeft(2, '0');

String frDate(DateTime? value) {
  if (value == null) return '—';
  return '${value.day} ${_months[value.month - 1]} ${value.year}';
}

String frDateTime(DateTime? value) {
  if (value == null) return '—';
  return '${frDate(value)} à ${twoDigits(value.hour)}:${twoDigits(value.minute)}';
}

String frShortDate(DateTime? value) {
  if (value == null) return '—';
  return '${twoDigits(value.day)}/${twoDigits(value.month)}/${value.year}';
}

String timeAgo(DateTime? value) {
  if (value == null) return '—';
  final diff = DateTime.now().difference(value);
  if (diff.inSeconds < 60) return 'à l’instant';
  if (diff.inMinutes < 60) return 'il y a ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'il y a ${diff.inHours} h';
  if (diff.inDays < 30) return 'il y a ${diff.inDays} j';
  return frDate(value);
}

String unitsLabel(int units) => units <= 1 ? '$units poche' : '$units poches';

String groupLabel(String group, String rh) => '$group$rh';

String roleLabel(String role) {
  switch (role) {
    case 'client':
      return 'Client';
    case 'hospital':
      return 'Personnel hospitalier';
    default:
      return role;
  }
}

String audienceLabel(String audience) {
  switch (audience) {
    case 'infants':
      return 'Nourrissons';
    case 'children':
      return 'Enfants';
    case 'adults':
      return 'Adultes';
    case 'pregnant':
      return 'Femmes enceintes';
    case 'all':
      return 'Tout public';
    default:
      return audience;
  }
}

String urgencyLabel(String value) {
  switch (value) {
    case 'critical':
      return 'Critique';
    case 'urgent':
      return 'Urgent';
    case 'planned':
      return 'Planifié';
    default:
      return value;
  }
}

Color urgencyColor(String value) {
  switch (value) {
    case 'critical':
      return const Color(0xFFC62828);
    case 'urgent':
      return const Color(0xFFB26A00);
    case 'planned':
      return hemoraBlue;
    default:
      return const Color(0xFF6B5F5A);
  }
}

String requestStatusLabel(String value) {
  switch (value) {
    case 'searching':
      return 'Recherche en cours';
    case 'donor_found':
      return 'Donneur trouvé';
    case 'fulfilled':
      return 'Satisfaite';
    case 'cancelled':
      return 'Annulée';
    case 'exhausted':
      return 'Rayon épuisé';
    default:
      return value;
  }
}

Color requestStatusColor(String value) {
  switch (value) {
    case 'searching':
      return hemoraAmber;
    case 'donor_found':
      return hemoraGreen;
    case 'fulfilled':
      return const Color(0xFF1B5E20);
    case 'cancelled':
      return const Color(0xFF6B5F5A);
    case 'exhausted':
      return const Color(0xFF8E1616);
    default:
      return const Color(0xFF6B5F5A);
  }
}

String offerStatusLabel(String value) {
  switch (value) {
    case 'sent':
      return 'Envoyée';
    case 'accepted':
      return 'Acceptée';
    case 'declined':
      return 'Refusée';
    case 'expired':
      return 'Expirée';
    case 'cancelled':
      return 'Annulée';
    default:
      return value;
  }
}

/// Une proposition est soit un don, soit une collecte (D2).
String proposalKindLabel(String value) =>
    value == 'campaign' ? 'Collecte' : 'Don';

String proposalStatusLabel(String value) {
  switch (value) {
    case 'pending':
      return 'En attente';
    case 'accepted':
      return 'Acceptée';
    case 'refused':
      return 'Refusée';
    case 'cancelled':
      return 'Annulée';
    default:
      return value;
  }
}

Color proposalStatusColor(String value) {
  switch (value) {
    case 'pending':
      return hemoraAmber;
    case 'accepted':
      return hemoraGreen;
    case 'refused':
      return const Color(0xFF8E1616);
    case 'cancelled':
      return const Color(0xFF6B5F5A);
    default:
      return const Color(0xFF6B5F5A);
  }
}

String appointmentStatusLabel(String value) {
  switch (value) {
    case 'booked':
      return 'Réservé';
    case 'checked_in':
      return 'Arrivé';
    case 'done':
      return 'Effectué';
    case 'cancelled':
      return 'Annulé';
    case 'no_show':
      return 'Absent';
    default:
      return value;
  }
}

String epidemicLevelLabel(String value) {
  switch (value) {
    case 'info':
      return 'Information';
    case 'warning':
      return 'Vigilance';
    case 'emergency':
      return 'Urgence';
    default:
      return value;
  }
}

Color epidemicLevelColor(String value) {
  switch (value) {
    case 'info':
      return hemoraBlue;
    case 'warning':
      return hemoraAmber;
    case 'emergency':
      return const Color(0xFFC62828);
    default:
      return const Color(0xFF6B5F5A);
  }
}

String epidemicStatusLabel(String value) {
  switch (value) {
    case 'pending':
      return 'En attente de validation';
    case 'published':
      return 'Publiée';
    case 'rejected':
      return 'Rejetée';
    default:
      return value;
  }
}

String errorText(Object error) {
  if (error is HemoraException) return error.message;
  return error.toString().replaceFirst('Exception: ', '');
}

String coordinates(double lat, double lng) =>
    '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}';

// ---------- retours utilisateur ----------

void showAppMessage(
  BuildContext context,
  String message, {
  bool error = false,
  SnackBarAction? action,
}) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      backgroundColor: error ? const Color(0xFF8E1616) : hemoraInk,
      content: Row(
        children: <Widget>[
          Icon(
            error ? Icons.error_outline : Icons.check_circle_outline,
            color: Colors.white,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
      action: action,
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirmer',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: const Color(0xFF8E1616))
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

// ---------- composants ----------

class BloodBadge extends StatelessWidget {
  const BloodBadge({super.key, required this.group, this.rh, this.size = 46});

  final String group;
  final String? rh;
  final double size;

  @override
  Widget build(BuildContext context) {
    final label = rh == null ? group : groupLabel(group, rh!);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: hemoraRed.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: hemoraRed.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: hemoraRed,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.30,
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = Colors.white,
    this.borderColor = hemoraLine,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
          ),
          child: child,
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: hemoraInk,
                  ),
                ),
                if (subtitle != null) ...<Widget>[
                  const SizedBox(height: 3),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF7A6C66),
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  const InfoRow({
    super.key,
    required this.label,
    required this.value,
    this.icon,
  });

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 16, color: const Color(0xFF8D7E77)),
            const SizedBox(width: 8),
          ],
          SizedBox(
            width: 118,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF7A6C66)),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: hemoraInk,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: hemoraRed.withValues(alpha: 0.07),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 30, color: hemoraRed),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: hemoraInk,
            ),
          ),
          if (message != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF7A6C66),
                height: 1.4,
              ),
            ),
          ],
          if (action != null) ...<Widget>[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});

  final Object error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.cloud_off, size: 34, color: Color(0xFF8D7E77)),
          const SizedBox(height: 12),
          Text(
            errorText(error),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: hemoraInk, height: 1.4),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Réessayer'),
          ),
        ],
      ),
    );
  }
}

/// Charge une donnée asynchrone, gère les états vide/erreur et se rafraîchit
/// automatiquement lorsqu'un événement serveur modifie les données.
class AsyncSection<T> extends StatefulWidget {
  const AsyncSection({
    super.key,
    required this.loader,
    required this.builder,
    this.session,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 28),
  });

  final Future<T> Function() loader;
  final Widget Function(
    BuildContext context,
    T data,
    Future<void> Function() refresh,
  )
  builder;
  final SessionController? session;
  final EdgeInsets padding;

  @override
  State<AsyncSection<T>> createState() => _AsyncSectionState<T>();
}

class _AsyncSectionState<T> extends State<AsyncSection<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;
  int _lastRevision = 0;

  @override
  void initState() {
    super.initState();
    _lastRevision = widget.session?.dataRevision ?? 0;
    widget.session?.addListener(_onSession);
    _load();
  }

  @override
  void didUpdateWidget(covariant AsyncSection<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session?.removeListener(_onSession);
      widget.session?.addListener(_onSession);
    }
  }

  @override
  void dispose() {
    widget.session?.removeListener(_onSession);
    super.dispose();
  }

  void _onSession() {
    final revision = widget.session?.dataRevision ?? 0;
    if (revision == _lastRevision) return;
    _lastRevision = revision;
    _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _loading = true);
    }
    try {
      final data = await widget.loader();
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      if (silent && _data != null) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_loading && data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 60),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
      );
    }
    if (_error != null && data == null) {
      return ErrorRetry(error: _error!, onRetry: _load);
    }
    if (data == null) {
      return const EmptyState(
        icon: Icons.inbox_outlined,
        title: 'Aucune donnée',
      );
    }
    return widget.builder(context, data, () => _load(silent: true));
  }
}

/// Champ de formulaire compact avec libellé au-dessus.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.child,
    this.hint,
  });

  final String label;
  final Widget child;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B5F5A),
          ),
        ),
        const SizedBox(height: 6),
        child,
        if (hint != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            hint!,
            style: const TextStyle(fontSize: 11, color: Color(0xFF8D7E77)),
          ),
        ],
      ],
    );
  }
}

/// Bandeau d'information coloré.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.color = hemoraAmber,
    this.icon = Icons.info_outline,
    this.title,
  });

  final String message;
  final Color color;
  final IconData icon;
  final String? title;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, size: 19, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (title != null) ...<Widget>[
                  Text(
                    title!,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: hemoraInk,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// En-tête de page : carte blanche bordée, icône teintée et titre.
class HeroHeader extends StatelessWidget {
  const HeroHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.icon = Icons.water_drop_outlined,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: hemoraLine),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: hemoraRed.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: hemoraRed, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    color: hemoraInk,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFF7A6C66),
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: 10),
            trailing!,
          ],
        ],
      ),
    );
  }
}

/// Carte statistique compacte.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.value,
    required this.label,
    this.color = hemoraRed,
    this.icon,
  });

  final String value;
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: hemoraLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (icon != null) ...<Widget>[
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 6),
          ],
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF7A6C66),
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- mise en page large ----------

/// Seuil (pixels logiques) à partir duquel la navigation du bas cède la place
/// au rail latéral.
const double railBreakpoint = 1000;

/// Largeur du panneau de saisie des écrans à deux colonnes.
const double twoPaneSideWidth = 420;

/// Largeur minimale laissée à l'aperçu, à droite du panneau de saisie.
const double twoPaneMinMainWidth = 480;

/// Seuil des écrans à deux colonnes : rail (76) + panneau (420) + aperçu
/// (480) + séparateur et marges.
const double twoPaneBreakpoint = 1040;

/// Largeur maximale du contenu principal sur très grand écran, pour éviter
/// des lignes de texte démesurées.
const double maxContentWidth = 1440;

/// Vrai si la navigation passe par le rail latéral.
bool usesRailLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= railBreakpoint;

/// Vrai si la fenêtre est assez large pour tenir deux colonnes.
bool isTwoPane(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= twoPaneBreakpoint;

/// Deux colonnes qui défilent indépendamment : `side` garde une largeur fixe
/// (formulaire de saisie, liste maître), `main` occupe le reste (aperçu).
///
/// À n'utiliser qu'au-dessus de [twoPaneBreakpoint] ; en dessous, l'appelant
/// conserve sa mise en page en une seule colonne.
class TwoPaneLayout extends StatelessWidget {
  const TwoPaneLayout({super.key, required this.side, required this.main});

  final Widget side;
  final Widget main;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(width: twoPaneSideWidth, child: side),
        const VerticalDivider(width: 1, thickness: 1, color: hemoraLine),
        Expanded(
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: main,
            ),
          ),
        ),
      ],
    );
  }
}

/// Borne la largeur d'une liste ou d'une colonne de contenu et la centre.
class ReadingWidth extends StatelessWidget {
  const ReadingWidth({super.key, required this.child, this.maxWidth = 880});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// Colonne de gauche des écrans maître-détail : titre, filtres et liste
/// défilante.
class SideList extends StatelessWidget {
  const SideList({
    super.key,
    required this.title,
    this.toolbar,
    required this.itemCount,
    required this.itemBuilder,
  });

  final String title;
  final Widget? toolbar;
  final int itemCount;
  final Widget Function(BuildContext context, int index) itemBuilder;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: hemoraInk,
            ),
          ),
        ),
        if (toolbar != null) ...<Widget>[
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: toolbar!,
          ),
          const SizedBox(height: 8),
        ],
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            itemCount: itemCount,
            itemBuilder: (BuildContext context, int index) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: itemBuilder(context, index),
            ),
          ),
        ),
      ],
    );
  }
}

/// Colonne de droite des écrans maître-détail : aperçu qui défile seul.
class DetailPane extends StatelessWidget {
  const DetailPane({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
      child: child,
    );
  }
}

/// Titre de l'aperçu d'un écran à deux colonnes.
class PaneTitle extends StatelessWidget {
  const PaneTitle({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: hemoraInk,
            height: 1.25,
          ),
        ),
        if (subtitle != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF7A6C66),
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }
}

/// Ligne sélectionnable et compacte d'une liste maître-détail.
class SelectableTile extends StatelessWidget {
  const SelectableTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.trailing,
    this.maxTitleLines = 1,
  });

  final bool selected;
  final VoidCallback onTap;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final int maxTitleLines;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? hemoraRed.withValues(alpha: 0.06) : Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? hemoraRed.withValues(alpha: 0.4) : hemoraLine,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, color: iconColor, size: 18),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: maxTitleLines,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF7A6C66),
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 6),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
