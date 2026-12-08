// Point d'entrée de l'application Hémora.
//
// La racine observe la session : présentation au premier lancement, puis
// connexion tant qu'aucun compte n'est authentifié, ensuite la coquille
// adaptée au rôle de l'utilisateur.

import 'package:flutter/material.dart';

import 'app_role.dart';
import 'core/storage.dart';
import 'core/theme.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'screens/onboarding_screen.dart';
import 'state/session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(HemoraApp(role: appRoleFromBuild()));
}

class HemoraApp extends StatefulWidget {
  const HemoraApp({super.key, required this.role});

  /// Chaque build sert un seul acteur : le rôle vient du flavor Android.
  final AppRole role;

  @override
  State<HemoraApp> createState() => _HemoraAppState();
}

class _HemoraAppState extends State<HemoraApp> {
  late final SessionController _session;

  @override
  void initState() {
    super.initState();
    _session = SessionController(AppStorage(), role: widget.role);
    _session.boot();
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: widget.role.appName,
      debugShowCheckedModeBanner: false,
      theme: buildHemoraTheme(),
      home: AnimatedBuilder(
        animation: _session,
        builder: (BuildContext context, Widget? child) {
          if (_session.booting) {
            return const _BootSplash();
          }
          if (_session.isAuthenticated) {
            return HomeShell(session: _session);
          }
          if (!_session.settings.introSeen) {
            return OnboardingScreen(
              onFinished: () => _session.setIntroSeen(true),
            );
          }
          return LoginScreen(
            session: _session,
            role: widget.role,
            onReplayIntro: () => _session.setIntroSeen(false),
          );
        },
      ),
    );
  }
}

/// Écran d'attente pendant la lecture de la session enregistrée.
class _BootSplash extends StatelessWidget {
  const _BootSplash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: hemoraDeep,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Image.asset(
            'assets/images/intro-don.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (_, _, _) => const ColoredBox(color: hemoraDeep),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0xB3000000),
                  Color(0xCC000000),
                  Color(0xF2000000),
                ],
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 62,
                  height: 62,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: hemoraRed,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Text(
                    'H',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'Hémora',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Le sang, plus près de ceux qui en ont besoin.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFE3D3CF), fontSize: 12.5),
                ),
                const SizedBox(height: 30),
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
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
