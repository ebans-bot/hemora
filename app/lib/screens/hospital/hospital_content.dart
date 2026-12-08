// Contenu & épidémies (carte D6, écran 7 de l'espace hôpital).
//
// Le centre publie le contenu éducatif que les clients consomment : les quiz
// santé (« Apprendre ») et les formations qui donnent une attestation. Il
// valide aussi les alertes sanitaires avant publication.

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/models.dart';
import '../../models/protocol_helpers.dart';
import '../../state/session.dart';
import 'hospital_epidemics.dart';

class _ContentData {
  const _ContentData({
    required this.themes,
    required this.trainings,
    required this.epidemics,
  });

  final List<QuizTheme> themes;
  final List<Training> trainings;
  final List<EpidemicAlert> epidemics;
}

class HospitalContentScreen extends StatelessWidget {
  const HospitalContentScreen({super.key, required this.session});

  final SessionController session;

  Future<_ContentData> _load() async {
    final results = await Future.wait<Map<String, dynamic>>(
      <Future<Map<String, dynamic>>>[
        session.api('quiz_theme_list'),
        session.api('training_list'),
        session.api('epidemic_list', <String, dynamic>{'status': 'pending'}),
      ],
    );
    return _ContentData(
      themes: asMapList(results[0]['themes']).map(QuizTheme.fromJson).toList(),
      trainings: asMapList(results[1]['trainings'])
          .map(Training.fromJson)
          .toList(),
      epidemics: asMapList(results[2]['alerts'])
          .map(EpidemicAlert.fromJson)
          .toList(),
    );
  }

  Future<void> _createQuiz(BuildContext context, Future<void> Function() refresh) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _QuizForm(session: session),
    );
    if (ok == true) {
      if (context.mounted) {
        showAppMessage(context, 'Quiz publié : les clients le voient déjà.');
      }
      await refresh();
    }
  }

  Future<void> _createTraining(
    BuildContext context,
    Future<void> Function() refresh,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TrainingForm(session: session),
    );
    if (ok == true) {
      if (context.mounted) {
        showAppMessage(context, 'Formation publiée avec ses leçons.');
      }
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contenu & épidémies')),
      body: AsyncSection<_ContentData>(
        session: session,
        loader: _load,
        builder:
            (
              BuildContext context,
              _ContentData data,
              Future<void> Function() refresh,
            ) {
              final Widget list = RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  children: <Widget>[
                    HeroHeader(
                      title: 'Contenu & épidémies',
                      subtitle:
                          'Publiez les quiz et formations du centre, validez '
                          'les alertes sanitaires.',
                      icon: Icons.auto_stories_outlined,
                    ),
                    SectionHeader(
                      title: 'Quiz santé',
                      subtitle: data.themes.isEmpty
                          ? 'Aucun quiz publié.'
                          : '${data.themes.length} quiz dans le catalogue client.',
                      trailing: isTwoPane(context)
                          ? null
                          : FilledButton.tonalIcon(
                              onPressed: () => _createQuiz(context, refresh),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Créer'),
                      ),
                    ),
                    if (data.themes.isEmpty)
                      const EmptyState(
                        icon: Icons.quiz_outlined,
                        title: 'Aucun quiz',
                        message:
                            'Un quiz se compose de questions à choix multiple '
                            'avec une bonne réponse.',
                      )
                    else
                      ...data.themes.map(
                        (QuizTheme theme) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            child: Row(
                              children: <Widget>[
                                Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: hemoraBlue.withValues(alpha: 0.09),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.quiz_outlined,
                                    color: hemoraBlue,
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        theme.title,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (theme.description.isNotEmpty)
                                        Text(
                                          theme.description,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: Color(0xFF7A6C66),
                                            height: 1.35,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const StatusChip(
                                  label: 'Publié',
                                  color: hemoraGreen,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    SectionHeader(
                      title: 'Formations',
                      subtitle: data.trainings.isEmpty
                          ? 'Aucune formation publiée.'
                          : '${data.trainings.length} formation(s) avec attestation.',
                      trailing: isTwoPane(context)
                          ? null
                          : FilledButton.tonalIcon(
                              onPressed: () => _createTraining(context, refresh),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Créer'),
                      ),
                    ),
                    if (data.trainings.isEmpty)
                      const EmptyState(
                        icon: Icons.school_outlined,
                        title: 'Aucune formation',
                        message:
                            'Une formation se compose de leçons ; sa dernière '
                            'étape délivre une attestation au client.',
                      )
                    else
                      ...data.trainings.map(
                        (Training training) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            child: Row(
                              children: <Widget>[
                                Container(
                                  padding: const EdgeInsets.all(9),
                                  decoration: BoxDecoration(
                                    color: hemoraGreen.withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    Icons.school_outlined,
                                    color: hemoraGreen,
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        training.title,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        training.theme.isEmpty
                                            ? training.description
                                            : '${training.theme} · ${training.description}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF7A6C66),
                                          height: 1.35,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const StatusChip(
                                  label: 'Publiée',
                                  color: hemoraGreen,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    SectionHeader(
                      title: 'Alertes sanitaires',
                      subtitle: data.epidemics.isEmpty
                          ? 'Aucune alerte en attente de validation.'
                          : '${data.epidemics.length} alerte(s) à vérifier avant publication.',
                      trailing: TextButton(
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  HospitalEpidemicsScreen(session: session),
                            ),
                          );
                          await refresh();
                        },
                        child: const Text('Valider'),
                      ),
                    ),
                    if (data.epidemics.isEmpty)
                      const InfoBanner(
                        message:
                            'Toutes les alertes reçues ont été traitées.',
                        color: hemoraGreen,
                        icon: Icons.verified_outlined,
                      )
                    else
                      ...data.epidemics.take(4).map(
                        (EpidemicAlert alert) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppCard(
                            borderColor: epidemicLevelColor(
                              alert.level,
                            ).withValues(alpha: 0.3),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  Icons.coronavirus_outlined,
                                  color: epidemicLevelColor(alert.level),
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${alert.title} · ${alert.zone}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                StatusChip(
                                  label: epidemicLevelLabel(alert.level),
                                  color: epidemicLevelColor(alert.level),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
              if (!isTwoPane(context)) return list;
              return TwoPaneLayout(
                side: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: _PublishPane(
                    session: session,
                    onPublished: (String message) {
                      showAppMessage(context, message);
                      refresh();
                    },
                  ),
                ),
                main: list,
              );
            },
      ),
    );
  }
}

// ---------- formulaires ----------

/// Panneau de publication affiché à côté de l'aperçu sur grand écran.
class _PublishPane extends StatefulWidget {
  const _PublishPane({required this.session, required this.onPublished});

  final SessionController session;
  final ValueChanged<String> onPublished;

  @override
  State<_PublishPane> createState() => _PublishPaneState();
}

class _PublishPaneState extends State<_PublishPane> {
  String _kind = 'quiz';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SegmentedButton<String>(
          segments: const <ButtonSegment<String>>[
            ButtonSegment<String>(
              value: 'quiz',
              label: Text('Quiz'),
              icon: Icon(Icons.quiz_outlined, size: 18),
            ),
            ButtonSegment<String>(
              value: 'training',
              label: Text('Formation'),
              icon: Icon(Icons.school_outlined, size: 18),
            ),
          ],
          selected: <String>{_kind},
          showSelectedIcon: false,
          onSelectionChanged: (Set<String> values) =>
              setState(() => _kind = values.first),
        ),
        const SizedBox(height: 12),
        Visibility(
          visible: _kind == 'quiz',
          maintainState: true,
          child: _QuizForm(
            session: widget.session,
            onCreated: () =>
                widget.onPublished('Quiz publié : les clients le voient déjà.'),
          ),
        ),
        Visibility(
          visible: _kind == 'training',
          maintainState: true,
          child: _TrainingForm(
            session: widget.session,
            onCreated: () =>
                widget.onPublished('Formation publiée avec ses leçons.'),
          ),
        ),
      ],
    );
  }
}

/// Brouillon de question : quatre propositions, une seule juste.
class _QuestionDraft {
  _QuestionDraft() {
    for (int i = 0; i < 4; i++) {
      options.add(TextEditingController());
    }
  }

  final TextEditingController prompt = TextEditingController();
  final TextEditingController explanation = TextEditingController();
  final List<TextEditingController> options = <TextEditingController>[];
  int correctIndex = 0;

  void dispose() {
    prompt.dispose();
    explanation.dispose();
    for (final TextEditingController option in options) {
      option.dispose();
    }
  }
}

/// Formulaire de quiz : boîte de dialogue sur téléphone, panneau à gauche sur
/// grand écran (voir [TwoPaneLayout]).
class _QuizForm extends StatefulWidget {
  const _QuizForm({required this.session, this.onCreated});

  final SessionController session;

  /// Renseigné en mode panneau : appelé après publication, sans fermer d'écran.
  final VoidCallback? onCreated;

  @override
  State<_QuizForm> createState() => _QuizFormState();
}

class _QuizFormState extends State<_QuizForm> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final List<_QuestionDraft> _questions = <_QuestionDraft>[_QuestionDraft()];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    for (final _QuestionDraft question in _questions) {
      question.dispose();
    }
    super.dispose();
  }

  /// Remet le panneau à zéro pour saisir le quiz suivant.
  void _reset() {
    _title.clear();
    _description.clear();
    for (final _QuestionDraft question in _questions) {
      question.dispose();
    }
    _questions
      ..clear()
      ..add(_QuestionDraft());
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Le titre du quiz est obligatoire.');
      return;
    }
    for (final _QuestionDraft question in _questions) {
      if (question.prompt.text.trim().isEmpty) {
        setState(() => _error = 'Chaque question doit être formulée.');
        return;
      }
      if (question.options.any(
        (TextEditingController c) => c.text.trim().isEmpty,
      )) {
        setState(() => _error = 'Remplissez les quatre propositions.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api('quiz_theme_create', <String, dynamic>{
        'title': _title.text.trim(),
        if (_description.text.trim().isNotEmpty)
          'description': _description.text.trim(),
        'questions': _questions
            .map(
              (_QuestionDraft q) => <String, dynamic>{
                'prompt': q.prompt.text.trim(),
                if (q.explanation.text.trim().isNotEmpty)
                  'explanation': q.explanation.text.trim(),
                'options': q.options
                    .map((TextEditingController c) => c.text.trim())
                    .toList(),
                'correct_index': q.correctIndex,
              },
            )
            .toList(),
      });
      if (!mounted) return;
      final onCreated = widget.onCreated;
      if (onCreated != null) {
        setState(() {
          _busy = false;
          _error = null;
          _reset();
        });
        onCreated();
        return;
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  List<Widget> _fields() => <Widget>[
    TextField(
      controller: _title,
      enabled: !_busy,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Titre du quiz',
        prefixIcon: Icon(Icons.title),
      ),
    ),
    const SizedBox(height: 10),
    TextField(
      controller: _description,
      enabled: !_busy,
      maxLines: 2,
      decoration: const InputDecoration(
        labelText: 'Description (facultatif)',
        prefixIcon: Icon(Icons.notes_outlined),
      ),
    ),
    const SizedBox(height: 14),
    ..._questions.asMap().entries.map((
      MapEntry<int, _QuestionDraft> entry,
    ) {
      final int index = entry.key;
      final _QuestionDraft question = entry.value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          color: const Color(0xFFFDFBFA),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Question ${index + 1}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_questions.length > 1)
                    IconButton(
                      tooltip: 'Retirer',
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _questions.removeAt(index).dispose();
                            }),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: hemoraRed,
                      ),
                    ),
                ],
              ),
              TextField(
                controller: question.prompt,
                enabled: !_busy,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Énoncé',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: question.explanation,
                enabled: !_busy,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Explication de la réponse (facultatif)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Propositions — cochez la bonne réponse',
                style: TextStyle(fontSize: 11, color: Color(0xFF6B5F5A)),
              ),
              const SizedBox(height: 4),
              ...question.options.asMap().entries.map((
                MapEntry<int, TextEditingController> option,
              ) {
                return Row(
                  children: <Widget>[
                    RadioGroup<int>(
                      groupValue: question.correctIndex,
                      onChanged: _busy
                          ? (int? _) {}
                          : (int? value) => setState(
                              () => question.correctIndex =
                                  value ?? question.correctIndex,
                            ),
                      child: Radio<int>(value: option.key),
                    ),
                    Expanded(
                      child: TextField(
                        controller: option.value,
                        enabled: !_busy,
                        decoration: InputDecoration(
                          hintText: 'Proposition ${option.key + 1}',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ],
          ),
        ),
      );
    }),
    OutlinedButton.icon(
      onPressed: _busy
          ? null
          : () => setState(() {
              _questions.add(_QuestionDraft());
            }),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Ajouter une question'),
    ),
    if (_error != null) ...<Widget>[
      const SizedBox(height: 12),
      InfoBanner(
        message: _error!,
        color: hemoraRed,
        icon: Icons.error_outline,
      ),
    ],
  ];

  Widget _submitButton(String label) {
    return FilledButton.icon(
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
          : const Icon(Icons.publish),
      label: Text(_busy ? 'Publication…' : label),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onCreated == null) {
      return AlertDialog(
        title: const Row(
          children: <Widget>[
            Icon(Icons.quiz_outlined, color: hemoraRed),
            SizedBox(width: 10),
            Expanded(child: Text('Publier un quiz')),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: _fields(),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          _submitButton('Publier'),
        ],
      );
    }
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.quiz_outlined, color: hemoraRed),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Nouveau quiz santé',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: hemoraInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Chaque question propose quatre réponses ; cochez la bonne.',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF7A6C66)),
          ),
          const SizedBox(height: 14),
          ..._fields(),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: _submitButton('Publier le quiz')),
        ],
      ),
    );
  }
}

class _LessonDraft {
  final TextEditingController title = TextEditingController();
  final TextEditingController body = TextEditingController();
  final TextEditingController image = TextEditingController();

  void dispose() {
    title.dispose();
    body.dispose();
    image.dispose();
  }
}

/// Formulaire de formation, en boîte de dialogue ou en panneau selon la largeur.
class _TrainingForm extends StatefulWidget {
  const _TrainingForm({required this.session, this.onCreated});

  final SessionController session;

  /// Renseigné en mode panneau : appelé après publication, sans fermer d'écran.
  final VoidCallback? onCreated;

  @override
  State<_TrainingForm> createState() => _TrainingFormState();
}

class _TrainingFormState extends State<_TrainingForm> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _theme = TextEditingController();
  final TextEditingController _description = TextEditingController();
  final List<_LessonDraft> _lessons = <_LessonDraft>[_LessonDraft()];
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _theme.dispose();
    _description.dispose();
    for (final _LessonDraft lesson in _lessons) {
      lesson.dispose();
    }
    super.dispose();
  }

  /// Remet le panneau à zéro pour saisir la formation suivante.
  void _reset() {
    _title.clear();
    _theme.clear();
    _description.clear();
    for (final _LessonDraft lesson in _lessons) {
      lesson.dispose();
    }
    _lessons
      ..clear()
      ..add(_LessonDraft());
  }

  Future<void> _submit() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Le titre de la formation est obligatoire.');
      return;
    }
    for (final _LessonDraft lesson in _lessons) {
      if (lesson.title.text.trim().isEmpty || lesson.body.text.trim().isEmpty) {
        setState(() => _error = 'Chaque leçon demande un titre et un contenu.');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.api('training_create', <String, dynamic>{
        'title': _title.text.trim(),
        if (_theme.text.trim().isNotEmpty) 'theme': _theme.text.trim(),
        if (_description.text.trim().isNotEmpty)
          'description': _description.text.trim(),
        'lessons': _lessons
            .map(
              (_LessonDraft l) => <String, dynamic>{
                'title': l.title.text.trim(),
                'body': l.body.text.trim(),
                if (l.image.text.trim().isNotEmpty)
                  'image_url': l.image.text.trim(),
              },
            )
            .toList(),
      });
      if (!mounted) return;
      final onCreated = widget.onCreated;
      if (onCreated != null) {
        setState(() {
          _busy = false;
          _error = null;
          _reset();
        });
        onCreated();
        return;
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = errorText(error);
      });
    }
  }

  List<Widget> _fields() => <Widget>[
    TextField(
      controller: _title,
      enabled: !_busy,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Titre de la formation',
        prefixIcon: Icon(Icons.title),
      ),
    ),
    const SizedBox(height: 10),
    TextField(
      controller: _theme,
      enabled: !_busy,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(
        labelText: 'Thème (facultatif)',
        hintText: 'Don de sang, Épidémies, Vaccination…',
        prefixIcon: Icon(Icons.sell_outlined),
      ),
    ),
    const SizedBox(height: 10),
    TextField(
      controller: _description,
      enabled: !_busy,
      maxLines: 2,
      decoration: const InputDecoration(
        labelText: 'Description (facultatif)',
        prefixIcon: Icon(Icons.notes_outlined),
      ),
    ),
    const SizedBox(height: 14),
    ..._lessons.asMap().entries.map((
      MapEntry<int, _LessonDraft> entry,
    ) {
      final int index = entry.key;
      final _LessonDraft lesson = entry.value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          color: const Color(0xFFFDFBFA),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Leçon ${index + 1}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_lessons.length > 1)
                    IconButton(
                      tooltip: 'Retirer',
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _lessons.removeAt(index).dispose();
                            }),
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                        color: hemoraRed,
                      ),
                    ),
                ],
              ),
              TextField(
                controller: lesson.title,
                enabled: !_busy,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Titre de la leçon',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: lesson.body,
                enabled: !_busy,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Contenu',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: lesson.image,
                enabled: !_busy,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Illustration (URL, facultatif)',
                  hintText: 'https://exemple.org/lecon.jpg',
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      );
    }),
    OutlinedButton.icon(
      onPressed: _busy
          ? null
          : () => setState(() {
              _lessons.add(_LessonDraft());
            }),
      icon: const Icon(Icons.add, size: 18),
      label: const Text('Ajouter une leçon'),
    ),
    if (_error != null) ...<Widget>[
      const SizedBox(height: 12),
      InfoBanner(
        message: _error!,
        color: hemoraRed,
        icon: Icons.error_outline,
      ),
    ],
  ];

  Widget _submitButton(String label) {
    return FilledButton.icon(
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
          : const Icon(Icons.publish),
      label: Text(_busy ? 'Publication…' : label),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onCreated == null) {
      return AlertDialog(
        title: const Row(
          children: <Widget>[
            Icon(Icons.school_outlined, color: hemoraRed),
            SizedBox(width: 10),
            Expanded(child: Text('Publier une formation')),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: _fields(),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Annuler'),
          ),
          _submitButton('Publier'),
        ],
      );
    }
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.school_outlined, color: hemoraRed),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Nouvelle formation',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: hemoraInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'La dernière leçon délivre une attestation au client.',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF7A6C66)),
          ),
          const SizedBox(height: 14),
          ..._fields(),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: _submitButton('Publier la formation'),
          ),
        ],
      ),
    );
  }
}
