// Analyses confidentielles du donneur (verrouillées par mot de passe).

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../state/session.dart';

class ClientResultsScreen extends StatefulWidget {
  const ClientResultsScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<ClientResultsScreen> createState() => _ClientResultsScreenState();
}

class _ClientResultsScreenState extends State<ClientResultsScreen> {
  final TextEditingController _password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  ResultsData? _unlocked;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<ResultsData> _load() async {
    final data = await widget.session.api('results_get');
    return ResultsData.fromJson(data);
  }

  Future<void> _unlock(Future<void> Function() refresh) async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Saisissez votre mot de passe.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await widget.session.api(
        'analyses_unlock',
        <String, dynamic>{'password': _password.text},
      );
      if (!mounted) return;
      setState(() {
        _unlocked = ResultsData.fromJson(data);
        _busy = false;
      });
      _password.clear();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  Future<void> _setPassword() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Protéger mes analyses'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Choisissez un mot de passe d’au moins 4 caractères. Il sera '
              'demandé à chaque consultation de vos résultats.',
              style: TextStyle(fontSize: 12.5, height: 1.45),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nouveau mot de passe',
                prefixIcon: Icon(Icons.lock_outline),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (result == null || result.isEmpty) {
      controller.dispose();
      return;
    }
    try {
      await widget.session.api('analyses_lock', <String, dynamic>{
        'password': result,
      });
      await widget.session.refreshProfile();
      if (!mounted) return;
      setState(() => _unlocked = null);
      if (mounted) {
        showAppMessage(
          context,
          'Analyses protégées. Le mot de passe sera demandé à la prochaine ouverture.',
        );
      }
    } catch (error) {
      if (mounted) showAppMessage(context, errorText(error), error: true);
    } finally {
      controller.dispose();
    }
  }

  Color _resultColor(String value) {
    final lower = value.toLowerCase();
    if (lower.contains('positif') || lower.contains('réactif')) {
      return const Color(0xFFC62828);
    }
    if (lower.contains('négatif') || lower.contains('non réactif')) {
      return hemoraGreen;
    }
    return const Color(0xFF6B5F5A);
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<ResultsData>(
      session: widget.session,
      loader: _load,
      builder:
          (
            BuildContext context,
            ResultsData data,
            Future<void> Function() refresh,
          ) {
            final unlocked = _unlocked;
            if (data.locked && unlocked == null) {
              return _buildLocked(data, refresh);
            }
            final results = unlocked?.results ?? data.results;
            final warning = unlocked?.warning ?? data.warning;
            return RefreshIndicator(
              onRefresh: refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: <Widget>[
                  const HeroHeader(
                    title: 'Mes analyses',
                    subtitle: 'Résultats de dépistage confidentiels, visibles uniquement par vous.',
                    icon: Icons.health_and_safety_outlined,
                  ),
                  const SizedBox(height: 12),
                  InfoBanner(
                    message: warning.isEmpty
                        ? 'Ces résultats sont confidentiels. En cas de doute, parlez-en à un professionnel de santé.'
                        : warning,
                    color: hemoraBlue,
                    icon: Icons.shield_outlined,
                    title: 'Confidentialité',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          unlocked != null
                              ? 'Consultation déverrouillée pour cette session.'
                              : 'Vos analyses sont protégées par mot de passe.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF7A6C66),
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _setPassword,
                        icon: const Icon(Icons.lock_reset, size: 16),
                        label: const Text(
                          'Changer',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (results.isEmpty)
                    const EmptyState(
                      icon: Icons.science_outlined,
                      title: 'Aucun résultat disponible',
                      message: 'Les résultats apparaîtront après votre prochain don et la validation par le laboratoire.',
                    )
                  else
                    ...results.map((TestResult result) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  const Icon(
                                    Icons.assignment_outlined,
                                    size: 18,
                                    color: hemoraRed,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Dépistage du ${frDate(result.createdAt)}',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 20),
                              _resultRow('VIH', result.hiv),
                              _resultRow('Hépatite B', result.hepatitisB),
                              _resultRow('Hépatite C', result.hepatitisC),
                              _resultRow('Syphilis', result.syphilis),
                              _resultRow('Paludisme', result.malaria),
                              _resultRow(
                                'Hémoglobine',
                                result.hemoglobin == 0
                                    ? '—'
                                    : '${result.hemoglobin.toStringAsFixed(1)} g/dL',
                              ),
                              if (result.notes.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 6),
                                Text(
                                  result.notes,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF7A6C66),
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _setPassword,
                    icon: const Icon(Icons.password),
                    label: const Text('Modifier le mot de passe'),
                  ),
                ],
              ),
            );
          },
    );
  }

  Widget _buildLocked(ResultsData data, Future<void> Function() refresh) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: <Widget>[
        const HeroHeader(
          title: 'Mes analyses',
          subtitle:
              'Vos résultats sont protégés. Déverrouillez pour les consulter.',
          icon: Icons.lock_outline,
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: hemoraRed.withValues(alpha: 0.07),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock, color: hemoraRed, size: 26),
              ),
              const SizedBox(height: 14),
              const Text(
                'Analyses verrouillées',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Saisissez le mot de passe choisi pour consulter vos résultats de dépistage.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Color(0xFF7A6C66),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _password,
                obscureText: _obscure,
                enabled: !_busy,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _unlock(refresh),
                decoration: InputDecoration(
                  labelText: 'Mot de passe',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 10),
                InfoBanner(
                  message: _error!,
                  color: hemoraRed,
                  icon: Icons.error_outline,
                ),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _busy ? null : () => _unlock(refresh),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.lock_open),
                label: Text(
                  _busy ? 'Vérification…' : 'Déverrouiller mes analyses',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _resultRow(String label, String value) {
    final color = _resultColor(value);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF6B5F5A)),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              value.isEmpty ? '—' : value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
