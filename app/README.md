# Hémora — application Flutter

Deux applications issues du même code, une par acteur : **client** et **hôpital**.
Le rôle vient du flavor de build, jamais d'un choix à l'écran. Elles parlent au
même serveur Go par TCP + TLS (voir `../docs/protocole.md`) et partagent la même
base de données.

## Lancer

```bash
flutter pub get
flutter run --flavor client     # application client
flutter run --flavor hospital   # application hôpital
```

Le flavor est obligatoire : `app_role.dart` lit `FLUTTER_APP_FLAVOR` et fixe
l'acteur de l'application. Pour lancer sans flavor (tests, appareil non
configuré) : `flutter run --dart-define=HEMORA_ROLE=hospital`.

## Version desktop (Windows / Linux)

Le même code tourne sur ordinateur : c'est pratique pour saisir les données
(campagnes, quiz, alertes, stock) au clavier plutôt qu'au téléphone. Les dossiers
`windows/` et `linux/` sont déjà présents ; rien n'est spécifique à Android dans
`lib/` (le client réseau utilise `dart:io`).

Les flavors n'existent pas sur desktop : le rôle passe par `--dart-define`.

```bash
# lancer directement
flutter run -d windows --dart-define=HEMORA_ROLE=hospital
flutter run -d windows --dart-define=HEMORA_ROLE=client

# produire les exécutables
flutter build windows --release --dart-define=HEMORA_ROLE=hospital
flutter build windows --release --dart-define=HEMORA_ROLE=client
```

Le chemin du projet ne doit contenir **aucun accent** : depuis un dossier comme
`Hémora_v2`, `flutter build windows` échoue sur `Unable to read file ... app.dill`.
Copier le projet dans un chemin simple (`C:\hemora\app`) pour compiler.

Les deux builds écrivent dans le même dossier `build\windows\x64\runner\Release\` :
le second écrase le premier. Copier le dossier après chaque build — c'est ce que
contiennent `dist\hopital\` et `dist\client\` livrés ici. L'`.exe` ne démarre pas
seul : il faut tout le contenu du dossier (`flutter_windows.dll`, `dartjni.dll`,
`data\`).

Sur l'ordinateur qui héberge le serveur Go, laisser l'hôte à `127.0.0.1` et le
port à `8000` dans les **Réglages** (TLS et certificat auto-signé activés).
Deux fenêtres peuvent tourner en même temps, une par rôle.

Prérequis Windows : la charge de travail **« Développement Desktop en C++ »**
de Visual Studio (Build Tools suffit). Sans elle, `flutter doctor` signale
« Visual Studio not installed » et `flutter build windows` échoue. Sur Linux :
`clang cmake ninja-build pkg-config libgtk-3-dev`.

Les **Réglages** s'ouvrent par l'icône discrète `⋯` en haut à droite de la
photographie, ou par un appui long sur la pastille « Hémora ». On y trouve :

- hôte et port du serveur ;
- émulateur Android : `10.0.2.2`, port `8000` ;
- Windows/Linux : `127.0.0.1`, port `8000` ;
- téléphone physique : IP LAN du PC, même réseau Wi-Fi.

Le serveur accepte **plusieurs appareils simultanément** (un client et un
hôpital, ou plusieurs de chaque) : chacun ouvre sa propre connexion et saisit
l'IP du PC, affichée par le serveur au démarrage sous
`msg="accessible aux appareils du même réseau"`.

Laisser **TLS** et **Accepter le certificat auto-signé** activés.

## Aucune donnée de test

L'application n'embarque **aucune donnée de test** : ni compte d'exemple, ni
numéro, ni jeton QR, ni mot de passe d'analyses. Les comptes se créent à
l'inscription (premier compte hôpital : centre créé et compte validé). Le serveur
local renvoyant le code de vérification, l'application le pré-remplit.

Le serveur démarre avec `HEMORA_SEED=none` (voir le `README.md` à la racine) :
la base est vide et ne contient que ce que la démonstration y saisit.

## Structure

```
lib/
├── main.dart          racine : session, écran de connexion ou coquille par rôle
├── app_role.dart      rôle du build (flavor client | hospital), pas un choix
├── core/              client TCP/TLS, protocole, stockage local, thème, widgets UI
├── models/            DTO et conversions JSON tolérantes
├── state/             SessionController (ChangeNotifier) + flux d'événements
├── screens/           login, home_shell, écrans par rôle et écrans partagés
└── widgets/           sélecteurs, QR, dialogue de position
```

`HomeShell` fournit une seule `Scaffold` avec barre d'onglets, cloche de
notifications et indicateur de connexion. Les écrans utilisés comme onglets
acceptent `embedded: true` pour ne pas empiler une seconde `AppBar`.

## iPhone (iOS)

Le dossier `ios/` est présent. La construction exige un **Mac** avec Xcode :
Flutter ne compile pas iOS depuis Windows. Prérequis sur le Mac : Xcode,
CocoaPods (`sudo gem install cocoapods`) et Flutter (`flutter doctor` doit
montrer « Xcode ... ✓ »).

1. Copier le projet sur le Mac.
2. `cd app && flutter pub get`
3. Brancher l'iPhone en USB, puis `flutter devices` pour lire son identifiant.
4. Ouvrir `ios/Runner.xcworkspace` dans Xcode, onglet **Signing & Capabilities**,
   choisir son compte Apple dans **Team**. Sans compte payant, l'app reste
   installée **7 jours** ; avec le programme développeur (99 $/an), 1 an et
   TestFlight.
5. Lancer l'application :

```bash
flutter run -d <identifiant-iphone> --dart-define=HEMORA_ROLE=client
flutter run -d <identifiant-iphone> --dart-define=HEMORA_ROLE=hospital
```

Les flavors `client` / `hospital` n'existent que sur Android. Sur iOS, le rôle
vient de `--dart-define=HEMORA_ROLE=...` (voir `lib/app_role.dart`). Pour un
build installable : `flutter build ipa --dart-define=HEMORA_ROLE=client`, puis
**Xcode → Window → Organizer** pour envoyer l'archive sur l'iPhone ou TestFlight.

### Permissions (déjà dans `ios/Runner/Info.plist`)

| Clé | Pourquoi |
|---|---|
| `NSCameraUsageDescription` | scanner le QR code d'un centre de santé |
| `NSLocalNetworkUsageDescription` | joindre le serveur Go sur le réseau local |

Au premier scan, iOS demande l'accès à l'appareil photo ; à la première
connexion, l'accès au réseau local. Refuser bloque le scan ou la connexion :
rouvrir **Réglages → Hémora** pour les réactiver.

Dans les **Réglages** de l'application, mettre l'IP LAN du PC (pas `127.0.0.1`),
port `8000`, TLS activé, certificat auto-signé accepté. L'iPhone et le PC
doivent être sur le même Wi-Fi, et le pare-feu Windows doit laisser passer le
port `8000`.

## Vérifications

```bash
flutter analyze
flutter test
```

Sur un chemin contenant un accent (`Hémora_v2`), `flutter analyze` et
`flutter test` échouent : lancer `dart analyze lib`, ou passer par un chemin
ASCII (`C:\hemora_dev`).

`dart:io` est utilisé pour les sockets : l'application ne fonctionne pas dans un
navigateur web. Le build Windows exige la charge de travail C++ de Visual Studio ;
le build Android exige une connexion stable pour Gradle/Kotlin.
