// Parcours de présentation : quatre écrans photographiques qui expliquent le
// service avant d'arriver à la connexion. Aucune donnée technique n'y figure.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onFinished});

  /// Appelé quand la personne termine le parcours (bouton « Commencer » ou
  /// « Passer »). La racine enregistre alors le choix et affiche la connexion.
  final VoidCallback onFinished;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Slide {
  const _Slide({
    required this.image,
    required this.eyebrow,
    required this.title,
    required this.body,
  });

  final String image;
  final String eyebrow;
  final String title;
  final String body;
}

const List<_Slide> _slides = <_Slide>[
  _Slide(
    image: 'assets/images/intro-don.jpg',
    eyebrow: 'Don du sang',
    title: 'Chaque poche peut sauver une vie.',
    body:
        'Hémora relie les hôpitaux, les donneurs et les familles du Cameroun, '
        'au moment où le besoin apparaît.',
  ),
  _Slide(
    image: 'assets/images/intro-hopital.jpg',
    eyebrow: 'Urgences',
    title: 'Une alerte, un donneur tout près.',
    body:
        'Le centre élargit progressivement sa recherche. Vous êtes prévenu '
        'seulement si votre groupe est compatible et que vous êtes disponible.',
  ),
  _Slide(
    image: 'assets/images/intro-analyses.jpg',
    eyebrow: 'Confidentialité',
    title: 'Vos analyses restent privées.',
    body:
        'Résultats protégés par un code personnel, visibles par vous et par '
        'l’équipe médicale qui vous suit. Jamais par les autres donneurs.',
  ),
  _Slide(
    image: 'assets/images/intro-famille.jpg',
    eyebrow: 'Famille et communauté',
    title: 'La santé de la mère et de l’enfant.',
    body:
        'Vaccinations, suivi de grossesse, demandes de sang : un seul espace '
        'pour les patients et leurs proches.',
  ),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final _Slide slide in _slides) {
      precacheImage(AssetImage(slide.image), context);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _last => _index == _slides.length - 1;

  void _next() {
    if (_last) {
      widget.onFinished();
      return;
    }
    HapticFeedback.selectionClick();
    _controller.nextPage(
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: hemoraDeep,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          PageView.builder(
            controller: _controller,
            itemCount: _slides.length,
            onPageChanged: (int value) => setState(() => _index = value),
            itemBuilder: (BuildContext context, int index) =>
                _SlidePage(slide: _slides[index], active: index == _index),
          ),
          _TopBar(onSkip: widget.onFinished),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _BottomControls(
              index: _index,
              count: _slides.length,
              last: _last,
              onNext: _next,
              onSkip: widget.onFinished,
            ),
          ),
        ],
      ),
    );
  }
}

class _SlidePage extends StatelessWidget {
  const _SlidePage({required this.slide, required this.active});

  final _Slide slide;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    final double height = MediaQuery.sizeOf(context).height;
    final bool wide = width > 620;
    final bool shortScreen = height < 700;

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        Image.asset(
          slide.image,
          fit: BoxFit.cover,
          alignment: const Alignment(0, -0.15),
          errorBuilder: (_, _, _) => const ColoredBox(color: hemoraDeep),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: <double>[0, 0.26, 0.52, 0.78, 1],
              colors: <Color>[
                Color(0x99000000),
                Color(0x33000000),
                Color(0x00000000),
                Color(0xB3000000),
                Color(0xF2000000),
              ],
            ),
          ),
        ),
        Positioned(
          left: wide ? 48 : 26,
          right: wide ? 48 : 26,
          bottom: wide
              ? 220
              : shortScreen
              ? 170
              : 196,
          child: AnimatedOpacity(
            opacity: active ? 1 : 0.25,
            duration: const Duration(milliseconds: 320),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(width: 34, height: 3, color: Colors.white),
                const SizedBox(height: 14),
                Text(
                  slide.eyebrow.toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xFFF3C9C2),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2.2,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  slide.title,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: shortScreen ? 27 : 31,
                    height: 1.16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    shadows: const <Shadow>[
                      Shadow(
                        color: Color(0x66000000),
                        blurRadius: 18,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Text(
                    slide.body,
                    style: const TextStyle(
                      color: Color(0xFFEADFDB),
                      fontSize: 14.5,
                      height: 1.55,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onSkip});

  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
        child: Row(
          children: <Widget>[
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: hemoraRed,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'H',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'Hémora',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: onSkip,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withValues(alpha: 0.14),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text(
                'Passer',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomControls extends StatelessWidget {
  const _BottomControls({
    required this.index,
    required this.count,
    required this.last,
    required this.onNext,
    required this.onSkip,
  });

  final int index;
  final int count;
  final bool last;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: List<Widget>.generate(count, (int i) {
                final bool active = i == index;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  margin: const EdgeInsets.only(right: 6),
                  width: active ? 28 : 7,
                  height: 4,
                  decoration: BoxDecoration(
                    color: active ? Colors.white : Colors.white38,
                    borderRadius: BorderRadius.circular(999),
                  ),
                );
              }),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: onNext,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: hemoraInk,
                  textStyle: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Text(last ? 'Commencer' : 'Continuer'),
              ),
            ),
            if (last)
              Center(
                child: TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFE7DAD6),
                  ),
                  child: const Text(
                    'J’ai déjà un compte',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
