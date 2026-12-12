# Hémora

> Le sang, plus près de ceux qui en ont besoin.

Hémora relie **donneurs de sang et hôpitaux** au Cameroun.
Le serveur lance une alerte à **rayon croissant** autour de l'hôpital demandeur, bascule
en **SMS** quand la push ne suffit pas, et deux applications servent les **deux acteurs**
depuis la même connexion.

Projet académique SUP'PTIC / ITT3-RC (programmation et application réseau).
Serveur **Go** imposé, interface **Flutter**, équipe de 3 personnes.

---

## 1. Ce qui est livré

| Bloc | État |
|---|---|
| Serveur TCP + TLS, protocole JSON à préfixe de longueur | fonctionnel |
| Authentification téléphone + code SMS (mode démo : code renvoyé) | fonctionnel |
| Moteur d'alerte à paliers 5 / 10 / 20 km + repli SMS | fonctionnel |
| Application Flutter unique, 2 acteurs (`client`, `hospital`), écrans métier par rôle | fonctionnel |
| Données de démonstration cohérentes (2 hôpitaux, 14 donneurs) | fonctionnel |
| Schéma MySQL / MariaDB de production | documenté dans `docs/schema.sql` |
| Documentation du protocole | `docs/protocole.md` |
| Scénario de démonstration | `docs/demo.md` |
| Tests Go (protocole, géo, API bout en bout) et tests Flutter | passent |

Le serveur scolaire n'utilise **aucune dépendance Go externe** : la persistance est un
magasin documentaire JSON (`server/data/hemora.json`). Le schéma MySQL / MariaDB cible
est fourni séparément pour la mise en production.

---

## 2. Arborescence

```
hémora/
├── README.md                 ce fichier
├── READMEapp.md              cahier des charges d'origine
├── docs/
│   ├── protocole.md          trame, enveloppe, messages, erreurs, moteur d'alerte
│   ├── schema.sql            schéma MySQL / MariaDB de production (30 tables)
│   └── demo.md               scénario de démonstration (hôpital d'abord)
├── server/
│   ├── go.mod                module hemora/server, Go 1.22, stdlib uniquement
│   ├── cmd/hemora-server/    point d'entrée
│   ├── internal/
│   │   ├── api/              DTO d'entrée/sortie
│   │   ├── auth/             codes SMS, mots de passe d'analyses, jetons
│   │   ├── config/           variables HEMORA_*
│   │   ├── engine/           moteur d'alerte à rayon croissant
│   │   ├── geo/              distance haversine, paliers
│   │   ├── hub/              clients connectés, diffusion d'événements
│   │   ├── model/            types du domaine
│   │   ├── notify/           push simulée + passerelle SMS (outbox en démo)
│   │   ├── protocol/         cadre, enveloppe, erreurs
│   │   ├── server/           acceptation, dispatch, handlers
│   │   ├── store/            persistance JSON + jeu de démonstration
│   │   └── tlscert/          certificat ECDSA auto-signé
│   └── data/                 créé au premier démarrage (ignoré par git)
└── app/
    ├── pubspec.yaml          shared_preferences, qr_flutter
    ├── lib/
    │   ├── main.dart         amorçage session + racine
    │   ├── core/             client TCP/TLS, protocole, stockage, thème, UI
    │   ├── models/           DTO Dart + conversions JSON
    │   ├── state/            SessionController (ChangeNotifier)
    │   ├── screens/          login, coquille par rôle, écrans métier
    │   └── widgets/          sélecteurs, QR, géolocalisation
    └── test/                 tests de trame et de conversions
```

---

## 3. Prérequis

- **Go 1.22+**
- **Flutter 3.24+** (testé avec Flutter 3.47 / Dart 3.13)
- Android Studio + SDK Android pour un téléphone ou un émulateur
- Windows/Linux desktop : chaîne C++ native (Visual Studio « Desktop development with C++ » sur Windows)
- Facultatif : MySQL 8+ ou MariaDB (WampServer) pour le schéma de production

> L'application utilise `dart:io` (`Socket`, `SecureSocket`) : elle fonctionne sur
> **Android, Windows, Linux et iOS**, mais **pas dans un navigateur web**. La version
> iOS se compile sur un Mac avec Xcode (voir `app/README.md`, section « iPhone »).

---

## 4. Démarrer le serveur

```bash
cd server
go run ./cmd/hemora-server
```

Sortie attendue (extraits) :

```
level=INFO msg="TLS activé" empreinte_sha256=... fichiers=certs
level=INFO msg="Hémora démarre" protocole="TCP + JSON (longueur 4 octets)" mode_demo=true paliers_km="[5 10 20]" attente_palier=1m0s sms_apres=25s
level=INFO msg="moteur d'alerte démarré" paliers_km="[5 10 20]" attente=1m0s
level=INFO msg="serveur Hémora à l'écoute" addr=[::]:8000 tls=true
level=INFO msg="alerte envoyée" request=req_demo_urgent tier=0 rayon_km=5 donneurs=2
```

Au premier lancement, `server/data/hemora.json` est créé avec le jeu de démonstration.
La demande `req_demo_urgent` (O−, critique) est prise en charge par le moteur au
premier balayage (toutes les 5 s).

### Variables d'environnement

| Variable | Défaut | Rôle |
|---|---|---|
| `HEMORA_ADDR` | `:8000` | adresse d'écoute |
| `HEMORA_DATA` | `data/hemora.json` | fichier de persistance |
| `HEMORA_CERT_DIR` | `certs` | dossier du certificat auto-signé |
| `HEMORA_TLS` | `true` | `false` pour du TCP clair |
| `HEMORA_DEV` | `true` | code SMS renvoyé, délais courts, outbox lisible |
| `HEMORA_SEED` | `none` | contenu créé quand le fichier de données est absent : `none`, `base` ou `demo` |
| `HEMORA_TIERS` | `5,10,20` | paliers de rayon en km |
| `HEMORA_TIER_WAIT` | `60s` (démo) / `10m` | attente avant le palier suivant |
| `HEMORA_SMS_AFTER` | `25s` (démo) / `4m` | délai avant le repli SMS |
| `HEMORA_LOG` | `info` | `debug`, `warn`, `error` |

Exemple « examen » : `HEMORA_TIER_WAIT=10s HEMORA_SMS_AFTER=5s go run ./cmd/hemora-server`.

> `HEMORA_ADDR=:8000` signifie « toutes les adresses réseau de ce PC, **port 8000
> uniquement** ». Le serveur n'ouvre aucun autre port. Pour n'accepter que le PC
> lui-même, utiliser `HEMORA_ADDR=127.0.0.1:8000`.

### Données simulées ou données réelles

Le serveur ne sème un jeu de données qu'au **premier** démarrage, quand le
fichier `data/hemora.json` n'existe pas. `HEMORA_SEED` choisit ce contenu :

| `HEMORA_SEED` | Contenu initial | Usage |
|---|---|---|
| `none` (défaut) | base totalement vide, même l'annuaire | **démonstration : tout se crée à l'inscription** |
| `base` | annuaire seul : les 2 hôpitaux et leurs QR (générés à la demande) | tests d'intégration |
| `demo` | jeu complet : 2 hôpitaux, 14 donneurs, comptes de démo, demandes, campagnes, quiz, alertes | tests techniques uniquement, jamais en soutenance |

Passer en mode réel sur votre PC :

```powershell
cd server
# base vide : aucun compte ni contenu de démonstration
$env:HEMORA_DB = "mysql"
$env:HEMORA_SEED = "none"   # valeur par défaut
go run ./cmd/hemora-server
```

Puis, dans les deux applications, s'inscrire avec de vrais numéros :

1. **hôpital** — le **premier** compte hôpital créé est activé automatiquement
   et crée son centre de santé (nom et ville saisis à l'inscription) ; c'est lui
   qui validera les comptes suivants (**Outils → Comptes à valider**) ;
2. **client** — actif dès l'inscription, avec son groupe sanguin et sa ville.

> `HEMORA_SEED` n'agit qu'au premier démarrage d'une base vide. Pour repartir de
> zéro, vider la base (`docs/schema.sql`) ou supprimer `server/data` en mode JSON.

### Repartir de zéro

```bash
# arrêter le serveur, puis :
rm -rf server/data server/certs
```

---

## 5. Démarrer l'application

```bash
cd app
flutter pub get
flutter run --flavor client     # application client
flutter run --flavor hospital   # application hôpital
```

### La communication est faite par un client Go

Sous Windows et Linux, l'application Flutter lance `hemora-client.exe`, écrit en
Go ([`goclient/`](goclient)), qui ouvre la connexion TCP/TLS et parle le
protocole. L'interface lui transmet les demandes par `stdin` et lit ses réponses
par `stdout`. Le protocole lui-même est partagé avec le serveur :
[`shared/protocol`](shared/protocol) est importé des deux côtés, il n'existe
qu'une seule définition des trames.

```bash
cd goclient
go build -o ../livraison/windows/client/hemora-client.exe ./cmd/hemora-client
go test ./...                       # tests unitaires
HEMORA_SMOKE=1 go test -run Smoke -v ./...   # bout en bout, serveur démarré
```

Le binaire doit rester **à côté** de `hemora_app.exe`. Sous Android et iOS,
Flutter ne lance pas de programme externe : le client Dart
(`app/lib/core/client_socket.dart`) parle le même protocole.

Deux applications distinctes partagent ce code, le même serveur et la même base :
chaque build sert **un seul acteur** (`client` ou `hospital`). Le rôle n'est donc
plus proposé à la connexion ; un compte de l'autre acteur est refusé avec un
message qui indique l'application à ouvrir.

Dans l'écran de connexion :

1. ouvrir les **Réglages** (icône discrète `⋯` en haut à droite de la photo, ou
   appui long sur la pastille « Hémora ») et vérifier l'hôte ;
2. sur émulateur Android, remplacer `127.0.0.1` par **`10.0.2.2`** ;
3. sur téléphone physique, mettre l'**IP LAN** de la machine qui exécute le serveur ;
4. laisser **TLS** et **accepter le certificat auto-signé** activés.

### Écrans d'entrée

Au premier lancement, quatre écrans photographiques présentent le service
(don du sang, alertes géolocalisées, confidentialité des analyses, santé de la
mère et de l'enfant), puis la connexion. **Passer** ou **Commencer** enregistre
le choix ; **Réglages → Revoir la présentation** le rejoue.

Seuls les éléments du parcours utilisateur sont affichés : numéro de téléphone
et code SMS (le rôle vient de l'application installée). L'adresse du serveur et
les informations de version sont regroupées dans la feuille **Réglages**, ouverte à la demande
(icône `⋯` ou appui long sur la pastille « Hémora »). Les photographies (Pexels)
et leurs auteurs sont listés dans
[`docs/credits-images.md`](docs/credits-images.md). Un aperçu de tous les écrans
(390 × 844) est visible dans
[`docs/captures/index.html`](docs/captures/index.html).

### Téléphone Android par USB (le plus fiable en démonstration)

```powershell
adb reverse tcp:8000 tcp:8000   # le téléphone joint le serveur du PC sur 127.0.0.1
cd app
flutter run --flavor client     # ou --flavor hospital
```

L'application garde son adresse par défaut `127.0.0.1:8000`. À refaire après chaque
rebranchement du câble USB.

### Plusieurs appareils sur le même réseau (Wi-Fi)

Le serveur écoute sur **toutes les interfaces** (`HEMORA_ADDR=:8000`) et ouvre
**une connexion indépendante par appareil** : plusieurs clients et plusieurs
hôpitaux peuvent être connectés **en même temps**, chacun avec sa session, sur la
même base. Il faut seulement que le PC et les téléphones soient sur le **même
sous-réseau** (même box ou même point d'accès).

1. Démarrer le serveur : il affiche l'adresse à saisir, par exemple
   `msg="accessible aux appareils du même réseau" hote=192.168.1.10 port=8000`
   (équivalent : `ipconfig`, *Adresse IPv4* de la carte Wi-Fi).
2. Autoriser le port une seule fois, dans un PowerShell **administrateur** :

   ```powershell
   New-NetFirewallRule -DisplayName "Hemora serveur" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Private
   ```

3. Dans chaque application → **Réglages** : hôte = cette IP, port `8000`, **TLS**
   activé, **certificat auto-signé** accepté. Le réglage est mémorisé par appareil.
4. Vérifier que l'indicateur de connexion passe à **Connecté** sur chaque appareil :
   `adb` n'est alors plus nécessaire.

> Certaines box isolent les appareils entre eux (« isolation client ») : la
> désactiver, ou partager la connexion du PC en point d'accès mobile pour que tous
> les téléphones soient sur le même sous-réseau.
> Si `HEMORA_ADDR` est fixé à `127.0.0.1:8000`, le serveur refuse les autres
> appareils et le démarrage affiche un avertissement.

### Installer l'APK compilé

```powershell
cd app
flutter build apk --debug --flavor client    # puis --flavor hospital
adb install -r build\app\outputs\flutter-apk\app-client-debug.apk
adb reverse tcp:8000 tcp:8000
```

L'APK produit fait environ 165 Mo (mode debug, toutes les architectures).

### Démonstration : deux appareils, deux applications

Les deux applications peuvent être installées côte à côte (`Hémora Client`,
`Hémora Hôpital`) et pointent vers le même serveur. **Aucun compte n'est
prérempli** : tout est créé pendant la démonstration.

1. **Hémora Hôpital** — s'inscrire avec le numéro du centre, le nom du centre et
   sa ville. Premier compte hôpital → centre créé, compte activé.
2. **Hémora Client** — s'inscrire avec un numéro de donneur, un nom, une ville et
   un groupe sanguin.
3. Le serveur local ne passe pas par une passerelle SMS : il renvoie le code de
   vérification, que l'application affiche et pré-remplit. Il suffit de valider.
4. L'hôpital valide ensuite les comptes suivants (personnel, clients) depuis
   **Outils → Comptes à valider**.

### Parcours par application

- **Hémora Client** : alertes reçues, réponse accepter/refuser, disponibilité et
  position, propositions de don ou de collecte, rendez-vous, historique des dons,
  résultats d'analyses verrouillés par mot de passe, abonnement à un hôpital par
  jeton QR, enfants, vaccins et rappels, campagnes, quiz, formations et
  attestations, alertes épidémiques.
- **Hémora Hôpital** : tableau de bord, stock par groupe, création et suivi des
  demandes, propositions reçues à valider, rendez-vous, enregistrement d'un don et
  saisie des analyses, QR et abonnés, campagnes, publication de quiz et formations,
  validation des alertes épidémiques, comptes à valider, vaccinations.

Dans chaque application, les écrans sont accessibles depuis la barre d'onglets et
la barre supérieure (cloche de notifications, badge de non-lus, indicateur de
connexion).

---

## 6. Protocole en bref

- TCP, TLS 1.2+ par défaut, port `8000`.
- Une trame = **4 octets big-endian** (longueur du JSON) + **un objet JSON**.
- Taille maximale d'une trame : **1 Mio**.
- Enveloppe : `{ "v": 1, "id": "...", "type": "...", "ok": true, "data": {...} }`
  ou `{ "v": 1, "id": "...", "ok": false, "error": { "code": "...", "message": "..." } }`.
- Événements serveur → client : `event` rempli, `id` absent (`alert_new`, `alert_cancelled`,
  `delivery_update`, `notification_new`, `request_update`, `stock_low`...).
- `ping` toutes les 25 s, coupure après 90 s d'inactivité.
- Erreurs normalisées : `bad_request`, `unauthorized`, `forbidden`, `not_found`,
  `conflict`, `pending_validation`, `unsupported`, `internal`.

Le contrat complet (table des messages, codes, moteur d'alerte, confidentialité,
versionnage) est dans [`docs/protocole.md`](docs/protocole.md).

---

## 7. Tests et vérifications

```bash
# serveur
cd server
go build ./...
go vet ./...
go test ./...

# application
cd app
dart analyze       # équivalent de flutter analyze, fiable sur un chemin accenté
flutter test       # à lancer depuis un chemin ASCII (voir ci-dessous)

# captures des écrans d'entrée (docs/captures/index.html, 390 × 844)
$env:HEMORA_CAPTURES='1'
flutter test --update-goldens test\captures_test.dart
```

> **Chemins accentués sous Windows** : le dossier du projet contient `é`, `'` et
> `&`. `flutter analyze` et `flutter test` y génèrent un fichier temporaire
> contenant ce chemin sans échapper l'apostrophe, d'où
> `FormatException: Unexpected end of input` /
> `String starting with ' must end with '`, **même quand le code est correct**.
> C'est un défaut de l'outil Flutter, pas du projet. `dart analyze` fonctionne
> partout ; pour les commandes `flutter`, passer par une jonction ASCII :
>
> ```powershell
> cmd /c mklink /J C:\hemora_dev "<chemin complet du projet>"
> cd C:\hemora_dev\app
> flutter analyze
> flutter test
> ```
>
> `flutter build apk` n'est pas concerné : Gradle reçoit déjà le chemin échappé.

### Construire un APK

```bash
cd app
flutter build apk --debug
```

Le premier build télécharge Gradle, le plugin Kotlin et les artefacts Android :
une connexion stable est nécessaire. En cas d'échec `Read timed out`, relancer la
commande ; les téléchargements déjà effectués sont conservés.

> **Chemins accentués sous Windows** : Gradle peut refuser un chemin contenant
> `é`, `'` ou `&`. Dans ce cas, copier `app/` vers un chemin ASCII
> (`C:\hemora_build`), y lancer `flutter pub get` puis `flutter build apk --debug`.

### Limites connues de l'environnement de développement

- `flutter build windows` exige la charge de travail C++ de Visual Studio.
- `flutter analyze` peut échouer sur un chemin accentué ; exécuter depuis un
  chemin ASCII ou une jonction (`mklink /J C:\hemora_app <chemin>\app`).
- Le certificat TLS est auto-signé : il doit être remplacé par un certificat
  d'autorité en production.

---

## 8. Sécurité et confidentialité

- Le numéro de téléphone est l'identifiant ; aucun mot de passe de compte.
- Les codes SMS expirent, sont limités en tentatives et hachés en base cible.
- Les résultats d'analyses sont protégés par un mot de passe distinct, haché
  avec sel ; l'accès est journalisé.
- Les listes publiques n'exposent ni nom, ni téléphone, ni position exacte des
  donneurs (position arrondie, vue `donors_public`).
- Les alertes épidémiques passent par une **file de validation** soignant avant
  diffusion ; la source officielle est conservée.
- En production : certificat TLS valide, `HEMORA_DEV=false`, passerelle SMS
  réelle, MySQL chiffré, sauvegardes, comptes SQL séparés.

---

## 9. Mise en production (résumé)

1. Créer la base : importer `docs/schema.sql` dans MySQL / MariaDB (onglet
   « Importer » de phpMyAdmin, ou `mysql -u root -p < docs/schema.sql`).
2. Porter `server/internal/store` sur un pilote MySQL (`go-sql-driver/mysql`) en
   conservant les signatures du store.
3. Brancher un fournisseur SMS (`internal/notify`) et une vraie push.
4. Fournir un certificat TLS signé et désactiver l'acceptation du certificat
   auto-signé dans l'application.
5. Passer `HEMORA_DEV=false` et ajuster les délais du moteur.
6. Déployer derrière un reverse proxy TCP (ou un service à IP fixe), puis
   publier l'application sur le Play Store.

---

## 10. Équipe et cadre

Projet SUP'PTIC / ITT3-RC — programmation et application réseau.
Trois personnes, moins d'un mois, avec trois repères fixes : moteur d'alerte,
parcours hôpital complet, puis application multi-rôles.

Le cahier des charges d'origine (problème, marché, planning, modèle économique)
reste disponible dans [`READMEapp.md`](READMEapp.md).
