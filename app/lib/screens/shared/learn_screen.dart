// Campagnes, quiz, formations, attestations et alertes sanitaires.

import 'package:flutter/material.dart';

import '../../core/protocol.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../state/session.dart';
import '../../widgets/remote_image.dart';

class LearnData {
  const LearnData({
    required this.campaigns,
    required this.themes,
    required this.trainings,
    required this.attestations,
    required this.attempts,
    required this.epidemics,
  });

  final List<Campaign> campaigns;
  final List<QuizTheme> themes;
  final List<Training> trainings;
  final List<Attestation> attestations;
  final List<QuizAttempt> attempts;
  final List<EpidemicAlert> epidemics;
}

class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key, required this.session});

  final SessionController session;

  Future<LearnData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        session.api('campaign_list'),
        session.api('quiz_theme_list'),
        session.api('training_list'),
        session.api('attestation_list'),
        session.api('quiz_attempts'),
        session.api('epidemic_list'),
      ],
    );
    return LearnData(
      campaigns: asMapList(results[0]['campaigns'])
          .map(Campaign.fromJson)
          .toList(),
      themes: asMapList(results[1]['themes']).map(QuizTheme.fromJson).toList(),
      trainings: asMapList(results[2]['trainings'])
          .map(Training.fromJson)
          .toList(),
      attestations: asMapList(results[3]['attestations'])
          .map(Attestation.fromJson)
          .toList(),
      attempts: asMapList(results[4]['attempts'])
          .map(QuizAttempt.fromJson)
          .toList(),
      epidemics: asMapList(results[5]['alerts'])
          .map(EpidemicAlert.fromJson)
          .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncSection<LearnData>(
      session: session,
      loader: _load,
      builder: (BuildContext context, LearnData data, Future<void> Function() refresh) {
        return RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            children: <Widget>[
              const HeroHeader(
                title: 'Apprendre et agir',
                subtitle: 'Campagnes de dépistage, quiz santé et formations certifiantes.',
                icon: Icons.school_outlined,
              ),
              const SectionHeader(
                title: 'Campagnes près de vous',
                subtitle: 'Dépistage, vaccination et collectes mobiles.',
              ),
              if (data.campaigns.isEmpty)
                const EmptyState(
                  icon: Icons.campaign_outlined,
                  title: 'Aucune campagne en cours',
                  message: 'Les centres publient régulièrement de nouvelles campagnes.',
                )
              else
                ...data.campaigns.map((Campaign campaign) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          if (campaign.imageUrl.isNotEmpty) ...<Widget>[
                            RemoteImage(
                              url: campaign.imageUrl,
                              height: 132,
                              icon: Icons.campaign_outlined,
                            ),
                            const SizedBox(height: 10),
                          ],
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.all(9),
                                decoration: BoxDecoration(
                                  color: hemoraRed.withValues(alpha: 0.09),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  Icons.campaign_outlined,
                                  size: 18,
                                  color: hemoraRed,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      campaign.title,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        height: 1.3,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      campaign.hospital.isEmpty
                                          ? campaign.location
                                          : '${campaign.hospital} · ${campaign.location}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF7A6C66),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (campaign.freeScreening)
                                const StatusChip(
                                  label: 'Gratuit',
                                  color: hemoraGreen,
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            campaign.description,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF5F5550),
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: <Widget>[
                              StatusChip(
                                label: frDate(campaign.startsAt),
                                color: hemoraBlue,
                                icon: Icons.event_outlined,
                              ),
                              if (campaign.proposalId.isNotEmpty)
                                const StatusChip(
                                  label: 'Proposée par un donneur',
                                  color: hemoraAmber,
                                  icon: Icons.handshake_outlined,
                                ),
                              ...campaign.audience.map(
                                (String audience) => StatusChip(
                                  label: audienceLabel(audience),
                                  color: const Color(0xFF6B5F5A),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              const SectionHeader(
                title: 'Quiz santé',
                subtitle:
                    'Testez vos connaissances et recevez les explications.',
              ),
              ...data.themes.map((QuizTheme theme) {
                final attempts = data.attempts
                    .where(
                      (QuizAttempt attempt) => attempt.theme == theme.title,
                    )
                    .toList();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              QuizScreen(session: session, theme: theme),
                        ),
                      );
                      await refresh();
                    },
                    child: Row(
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: hemoraBlue.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.quiz_outlined,
                            color: hemoraBlue,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                theme.title,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                theme.description,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF7A6C66),
                                  height: 1.35,
                                ),
                              ),
                              if (attempts.isNotEmpty) ...<Widget>[
                                const SizedBox(height: 4),
                                Text(
                                  'Meilleur score : ${attempts.map((QuizAttempt a) => a.score).reduce((int a, int b) => a > b ? a : b)}/${attempts.first.total}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: hemoraGreen,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: Color(0xFFB3A7A0),
                        ),
                      ],
                    ),
                  ),
                );
              }),
              const SectionHeader(
                title: 'Formations courtes',
                subtitle: 'Quelques minutes pour sauver des vies.',
              ),
              ...data.trainings.map((Training training) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AppCard(
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => TrainingScreen(
                            session: session,
                            trainingId: training.id,
                          ),
                        ),
                      );
                      await refresh();
                    },
                    child: Row(
                      children: <Widget>[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: hemoraGreen.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.menu_book_outlined,
                            color: hemoraGreen,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                training.title,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                training.description,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF7A6C66),
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (training.completed)
                          const StatusChip(
                            label: 'Terminée',
                            color: hemoraGreen,
                            icon: Icons.check,
                          )
                        else
                          const Icon(
                            Icons.chevron_right,
                            color: Color(0xFFB3A7A0),
                          ),
                      ],
                    ),
                  ),
                );
              }),
              if (data.attestations.isNotEmpty) ...<Widget>[
                const SectionHeader(
                  title: 'Mes attestations',
                  subtitle:
                      'Vos formations validées, avec une référence unique.',
                ),
                ...data.attestations.map(
                  (Attestation attestation) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: AppCard(
                      color: const Color(0xFFF2FAF2),
                      borderColor: hemoraGreen.withValues(alpha: 0.3),
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.workspace_premium_outlined,
                            color: hemoraGreen,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  attestation.training,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Réf. ${attestation.reference} · ${frDate(attestation.issuedAt)}',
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
              const SectionHeader(
                title: 'Alertes sanitaires',
                subtitle: 'Informations validées par les autorités de santé.',
              ),
              if (data.epidemics.isEmpty)
                const EmptyState(
                  icon: Icons.health_and_safety_outlined,
                  title: 'Aucune alerte publiée',
                  message:
                      'Les alertes validées par un hôpital apparaîtront ici.',
                )
              else
                ...data.epidemics.map((EpidemicAlert alert) {
                  final color = epidemicLevelColor(alert.level);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: AppCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  alert.title,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusChip(
                                label: epidemicLevelLabel(alert.level),
                                color: color,
                              ),
                            ],
                          ),
                          if (alert.imageUrl.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 8),
                            RemoteImage(
                              url: alert.imageUrl,
                              height: 120,
                              icon: Icons.coronavirus_outlined,
                            ),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            alert.body,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFF5F5550),
                              height: 1.45,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${alert.zone} · Source : ${alert.sourceName} · ${timeAgo(alert.publishedAt)}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF8D7E77),
                            ),
                          ),
                          if (alert.sourceUrl.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 2),
                            SelectableText(
                              alert.sourceUrl,
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: hemoraBlue,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

// ---------- quiz ----------

class _QuizData {
  const _QuizData({required this.theme, required this.questions});

  final QuizTheme theme;
  final List<QuizQuestion> questions;
}

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key, required this.session, required this.theme});

  final SessionController session;
  final QuizTheme theme;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final Map<String, String> _selected = <String, String>{};
  late Future<_QuizData> _future;
  QuizAttempt? _attempt;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_QuizData> _load() async {
    final data = await widget.session.api('quiz_get', <String, dynamic>{
      'theme_id': widget.theme.id,
    });
    return _QuizData(
      theme: QuizTheme.fromJson(asMap(data['theme'])),
      questions: asMapList(data['questions'])
          .map(QuizQuestion.fromJson)
          .toList(),
    );
  }

  Future<void> _submit(_QuizData data) async {
    if (_selected.length < data.questions.length) {
      showAppMessage(
        context,
        'Répondez à toutes les questions avant de valider.',
        error: true,
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final answers = data.questions
          .map(
            (QuizQuestion question) => QuizSubmission(
              questionId: question.id,
              optionId: _selected[question.id]!,
            ),
          )
          .toList();
      final result = await widget.session.api('quiz_submit', <String, dynamic>{
        'theme_id': widget.theme.id,
        'answers': answers.map((QuizSubmission a) => a.toJson()).toList(),
      });
      if (!mounted) return;
      setState(() {
        _attempt = QuizAttempt.fromJson(asMap(result['attempt']));
        _submitting = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _submitting = false);
        showAppMessage(context, errorText(error), error: true);
      }
    }
  }

  TextSpan _promptSpan(String text) {
    const base = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 1.4,
      color: hemoraInk,
    );
    final parts = text.split('**');
    return TextSpan(
      style: base,
      children: List<TextSpan>.generate(parts.length, (int index) {
        return TextSpan(
          text: parts[index],
          style: index.isOdd
              ? base.copyWith(fontWeight: FontWeight.w800, color: hemoraRed)
              : base,
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.theme.title)),
      body: FutureBuilder<_QuizData>(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<_QuizData> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorRetry(
              error: snapshot.error!,
              onRetry: () async => setState(() => _future = _load()),
            );
          }
          final data = snapshot.data!;
          final attempt = _attempt;
          if (attempt != null) {
            return _buildResult(data, attempt);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: <Widget>[
              InfoBanner(
                message:
                    '${data.questions.length} questions · une seule réponse par question. '
                    'Vous recevrez une explication pour chaque réponse.',
                color: hemoraBlue,
                icon: Icons.lightbulb_outline,
              ),
              ...data.questions.asMap().entries.map((
                MapEntry<int, QuizQuestion> entry,
              ) {
                final question = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text.rich(
                          TextSpan(
                            children: <InlineSpan>[
                              TextSpan(
                                text: 'Question ${entry.key + 1} · ',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: hemoraRed,
                                ),
                              ),
                              _promptSpan(question.prompt),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...question.options.map((QuizOption option) {
                          final selected = _selected[question.id] == option.id;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 7),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => setState(
                                () => _selected[question.id] = option.id,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? hemoraRed.withValues(alpha: 0.08)
                                      : const Color(0xFFFBF9F7),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: selected ? hemoraRed : hemoraLine,
                                    width: selected ? 1.4 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Icon(
                                      selected
                                          ? Icons.radio_button_checked
                                          : Icons.radio_button_off,
                                      size: 18,
                                      color: selected
                                          ? hemoraRed
                                          : const Color(0xFF9A8C85),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        option.label,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: selected
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: hemoraInk,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submitting ? null : () => _submit(data),
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _submitting ? 'Correction…' : 'Valider mes réponses',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildResult(_QuizData data, QuizAttempt attempt) {
    final lines = <String, QuizResultLine>{
      for (final QuizResultLine line in attempt.lines) line.questionId: line,
    };
    final color = attempt.passed ? hemoraGreen : hemoraAmber;
    String labelFor(QuizQuestion question, String? optionId) {
      if (optionId == null || optionId.isEmpty) return '—';
      for (final QuizOption option in question.options) {
        if (option.id == optionId) return option.label;
      }
      return optionId;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[
                color.withValues(alpha: 0.95),
                color.withValues(alpha: 0.75),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: <Widget>[
              const Icon(
                Icons.emoji_events_outlined,
                color: Colors.white,
                size: 34,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      attempt.passed
                          ? 'Bravo, quiz réussi !'
                          : 'Continuez, vous progressez',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${attempt.score}/${attempt.total} bonnes réponses · ${attempt.theme}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ...data.questions.map((QuizQuestion question) {
          final line = lines[question.id];
          final correct = line?.correct ?? false;
          final yourOption = labelFor(question, line?.yourOption);
          final correctOption = labelFor(question, line?.correctOption);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Icon(
                        correct ? Icons.check_circle : Icons.cancel,
                        size: 19,
                        color: correct ? hemoraGreen : hemoraRed,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text.rich(_promptSpan(question.prompt))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Votre réponse : $yourOption',
                    style: TextStyle(
                      fontSize: 12,
                      color: correct ? hemoraGreen : const Color(0xFF8E1616),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!correct)
                    Text(
                      'Bonne réponse : $correctOption',
                      style: const TextStyle(
                        fontSize: 12,
                        color: hemoraGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (question.explanation.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      question.explanation.replaceAll('**', ''),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF5F5550),
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
        OutlinedButton.icon(
          onPressed: () => setState(() {
            _attempt = null;
            _selected.clear();
          }),
          icon: const Icon(Icons.replay),
          label: const Text('Recommencer le quiz'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Retour'),
        ),
      ],
    );
  }
}

// ---------- formation ----------

class _TrainingData {
  const _TrainingData({required this.training});

  final Training training;
}

class TrainingScreen extends StatefulWidget {
  const TrainingScreen({
    super.key,
    required this.session,
    required this.trainingId,
  });

  final SessionController session;
  final String trainingId;

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  late Future<_TrainingData> _future;
  bool _completing = false;
  Attestation? _attestation;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_TrainingData> _load() async {
    final data = await widget.session.api('training_get', <String, dynamic>{
      'id': widget.trainingId,
    });
    return _TrainingData(training: Training.fromJson(asMap(data['training'])));
  }

  Future<void> _complete(Training training) async {
    setState(() => _completing = true);
    try {
      final data = await widget.session.api(
        'training_complete',
        <String, dynamic>{'id': training.id},
      );
      final attestation = Attestation.fromJson(asMap(data['attestation']));
      if (!mounted) return;
      setState(() {
        _completing = false;
        _attestation = attestation;
      });
      await showDialog<void>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Row(
            children: <Widget>[
              Icon(Icons.workspace_premium, color: hemoraGreen),
              SizedBox(width: 8),
              Expanded(child: Text('Formation terminée')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Votre attestation « ${attestation.training} » est disponible.',
              ),
              const SizedBox(height: 10),
              SelectableText(
                attestation.reference,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
      setState(() => _future = _load());
    } catch (error) {
      if (mounted) {
        setState(() => _completing = false);
        showAppMessage(context, errorText(error), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Formation')),
      body: FutureBuilder<_TrainingData>(
        future: _future,
        builder: (BuildContext context, AsyncSnapshot<_TrainingData> snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ErrorRetry(
              error: snapshot.error!,
              onRetry: () async => setState(() => _future = _load()),
            );
          }
          final training = snapshot.data!.training;
          final completed = training.completed || _attestation != null;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: <Widget>[
              HeroHeader(
                title: training.title,
                subtitle: training.description,
                icon: Icons.menu_book_outlined,
              ),
              const SizedBox(height: 12),
              if (completed)
                const InfoBanner(
                  message: 'Vous avez terminé cette formation. Votre attestation est disponible dans l’onglet Apprendre.',
                  color: hemoraGreen,
                  icon: Icons.verified_outlined,
                ),
              ...training.lessons.asMap().entries.map(
                (MapEntry<int, Lesson> entry) => Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: hemoraRed.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${entry.key + 1}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: hemoraRed,
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Text(
                                entry.value.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (entry.value.imageUrl.isNotEmpty) ...<Widget>[
                          const SizedBox(height: 8),
                          RemoteImage(
                            url: entry.value.imageUrl,
                            height: 150,
                            icon: Icons.menu_book_outlined,
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          entry.value.body,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF5F5550),
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (!completed)
                FilledButton.icon(
                  onPressed: _completing ? null : () => _complete(training),
                  icon: _completing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.workspace_premium_outlined),
                  label: Text(
                    _completing
                        ? 'Validation…'
                        : 'Terminer et obtenir mon attestation',
                  ),
                )
              else if (_attestation != null)
                InfoBanner(
                  message:
                      'Référence de votre attestation : ${_attestation!.reference}',
                  color: hemoraGreen,
                  icon: Icons.workspace_premium_outlined,
                ),
            ],
          );
        },
      ),
    );
  }
}
