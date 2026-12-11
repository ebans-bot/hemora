# Commandes de test — Hémora

Toutes les commandes de vérification du projet, réunies ici.
Le détail et les explications sont dans [`../README.md`](../README.md) §7, le scénario
de soutenance dans [`demo.md`](demo.md), l'architecture du serveur dans
[`serveur-go-explique.md`](serveur-go-explique.md).

---

## 0. Le piège du chemin accenté (à lire une fois)

Le dossier du projet contient `é`, `'` et `&`. `flutter analyze`, `flutter test` et
certaines commandes Gradle y génèrent un fichier temporaire mal échappé, d'où :

```
FormatException: Unexpected end of input
String starting with ' must end with '
```

**même quand le code est correct.** Ce n'est pas un bug du projet.

Deux contournements :

| Commande | Sur chemin accenté | Solution |
|---|---|---|
| `go build` / `go vet` / `go test` | fonctionne | rien à faire |
| `dart analyze` | fonctionne | rien à faire |
| `flutter analyze` / `flutter test` | échoue | jonction ASCII (ci-dessous) |
| `flutter build apk` | fonctionne en général | si Gradle refuse, copier `app/` vers `C:\hemora_build` |

Créer la jonction une seule fois (PowerShell, pas besoin d'être administrateur) :

```powershell
cmd /c mklink /J C:\hemora_dev "C:\Users\HP\Desktop\Hémora_v2"
```

Puis toujours travailler depuis `C:\hemora_dev` pour les commandes `flutter` :

```powershell
cd C:\hemora_dev
```

> En Git Bash, la même commande s'écrit `cmd //c mklink /J C:/hemora_dev "C:/Users/HP/Desktop/Hémora_v2"`.

---

## 1. Serveur Go

### Vérification complète (à lancer avant chaque rendu)

```powershell
cd C:\hemora_dev\server
go build ./...
go vet ./...
go test ./...
```

En une seule ligne, avec les codes de sortie :

```powershell
cd C:\hemora_dev\server; go build ./...; echo "BUILD=$LASTEXITCODE"; go vet ./...; echo "VET=$LASTEXITCODE"; go test ./...; echo "TEST=$LASTEXITCODE"
```

Attendu : trois fois `0`, et `ok hemora/server/internal/...` pour chaque paquet.

### Un paquet précis, en détail

```powershell
go test ./internal/protocol -v      # trame : aller-retour, trame trop grande
go test ./internal/geo -v           # haversine et paliers
go test ./internal/server -v        # parcours bout en bout sur un vrai socket
go test ./internal/store -v         # jeu de données initial
```

### Un seul test

```powershell
go test ./internal/server -run TestCoreBloodRequestFlow -v
```

### Ce que couvrent les tests

**`internal/server` — 9 tests d'intégration** (`server_test.go`) : le serveur est
démarré sur un port éphémère, un client TCP réel s'y connecte et parle le protocole.

| Test | Ce qu'il prouve |
|---|---|
| `TestCoreBloodRequestFlow` | demande → alerte → acceptation → don → stock mis à jour |
| `TestAuthRejectsWrongCode` | un mauvais code SMS est refusé |
| `TestClientCannotCreateBloodRequest` | un donneur ne peut pas créer une demande (rôle) |
| `TestHospitalValidatesSecondHospitalAccount` | validation d'un second compte hôpital |
| `TestFirstHospitalAccountBootstrapsRealDatabase` | le premier hôpital crée son centre |
| `TestDonorRegistrationKeepsBloodGroupAndCity` | groupe sanguin et ville conservés |
| `TestQuizAndTraining` | publication et lecture des contenus |
| `TestHospitalPublishesContent` | publication côté hôpital |
| `TestUnknownMessageType` | un type inconnu renvoie `unsupported`, pas une coupure |

**`internal/protocol` — 2 tests** : `TestFrameRoundTrip` (4 octets big-endian + JSON),
`TestFrameTooLarge` (refus au-delà de 1 Mio).

**`internal/geo` — 2 tests** : `TestDistance` (haversine), `TestCompatibility`.

**`internal/store` — 5 tests** : `TestSeedDemoContientLeJeuDeDemonstration`,
`TestSeedBaseNeContientAucuneDonneeSimulee`, `TestSeedNoneDonneUneBaseVide`,
`TestParseSeedMode`, `TestOpenNeResemePasUneBaseExistante`.

> Les tests Go tournent sur une base temporaire : ils ne touchent pas
> `server/data/hemora.json`.

---

## 2. Application Flutter

```powershell
cd C:\hemora_dev\app
flutter pub get
dart analyze
flutter test
```

`dart analyze` remplace `flutter analyze` et fonctionne même sur le chemin accenté.
Pour `flutter test`, il faut être passé par `C:\hemora_dev` (section 0).

### Un fichier de test précis

```powershell
flutter test test\widget_test.dart
flutter test test\layout_test.dart
flutter test test\entry_screens_test.dart
```

### Ce que couvrent les tests

| Fichier | Contenu |
|---|---|
| `test/widget_test.dart` | conversion JSON des modèles, trame du protocole |
| `test/layout_test.dart` | mise en page : rail à partir de 1000 px, largeur maximale 1440 |
| `test/entry_screens_test.dart` | écrans d'entrée et connexion |
| `test/captures_test.dart` | captures 390 × 844 pour `docs/captures/index.html` — **désactivé par défaut** |

### Captures d'écran

Les captures ne sont produites que sur demande explicite (sinon elles ralentissent
`flutter test` et échouent sur une machine sans les polices attendues) :

```powershell
cd C:\hemora_dev\app
$env:HEMORA_CAPTURES='1'
flutter test --update-goldens test\captures_test.dart
Remove-Item Env:\HEMORA_CAPTURES
```

Les images sont écrites dans `docs/captures/`. L'aperçu HTML s'ouvre ensuite en
double-cliquant `docs/captures/index.html`.

---

## 3. Compilations

```powershell
# APK (depuis le chemin accenté : Gradle reçoit déjà le chemin échappé)
cd C:\Users\HP\Desktop\Hémora_v2\app
flutter build apk --debug --flavor client
flutter build apk --debug --flavor hospital

# Paquet destiné au Wi-Fi : graver l'IP du PC comme adresse par défaut
flutter build apk --release --flavor client --dart-define=HEMORA_HOST=192.168.137.30
flutter build apk --release --flavor hospital --dart-define=HEMORA_HOST=192.168.137.30

# Si le build release échoue sur « Unable to read file ... app.dill »
# (chemin accenté de Windows), compiler depuis une copie ASCII :
#   copier app/ vers C:\hemora_build (sans build/ ni .dart_tool/) puis y lancer
#   les mêmes commandes flutter build apk.

# Windows (exige la charge de travail C++ de Visual Studio)
flutter build windows
```

Les APK sortent dans `app\build\app\outputs\flutter-apk\` ; les versions livrées sont
copiées dans `app\dist\apk\`. L'exécutable hôpital Windows est dans `app\dist\hopital\`.

---

## 4. Démonstration bout en bout

### Serveur avec des délais courts

```powershell
cd C:\Users\HP\Desktop\Hémora_v2\server
$env:HEMORA_TIER_WAIT="2m"
$env:HEMORA_SMS_AFTER="20s"
go run ./cmd/hemora-server
```

Lignes attendues au démarrage :

```
level=INFO msg="TLS activé" empreinte_sha256=...
level=INFO msg="Hémora démarre" ... paliers_km="[5 10 20]" attente_palier=2m0s sms_apres=20s
level=INFO msg="moteur d'alerte démarré" attente=2m0s
level=INFO msg="serveur Hémora à l'écoute" addr=[::]:8000 tls=true
```

En mode examen, tout accélérer encore :

```powershell
$env:HEMORA_TIER_WAIT="10s"; $env:HEMORA_SMS_AFTER="5s"
go run ./cmd/hemora-server
```

### Téléphone par USB

```powershell
cd C:\Users\HP\Desktop\Hémora_v2\app
adb devices                          # doit lister l'appareil
adb reverse tcp:8000 tcp:8000        # à refaire après chaque rebranchement
flutter run --flavor client          # ou --flavor hospital
```

Installation d'un APK déjà compilé :

```powershell
adb install -r build\app\outputs\flutter-apk\app-client-debug.apk
adb reverse tcp:8000 tcp:8000
```

### Plusieurs appareils en Wi-Fi

```powershell
ipconfig                                          # relever l'adresse IPv4 du PC
Test-NetConnection -ComputerName 127.0.0.1 -Port 8000   # le serveur répond-il ?
```

Autoriser le port une fois, dans un PowerShell **administrateur** :

```powershell
New-NetFirewallRule -DisplayName "Hemora serveur v2" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Private
```

Vérifier une règle existante :

```powershell
Get-NetFirewallRule -DisplayName "Hemora serveur v2" | Format-List Name,Enabled,Direction,Action,Profile
Get-NetFirewallPortFilter -AssociatedNetFirewallRule (Get-NetFirewallRule -DisplayName "Hemora serveur v2") | Format-List Protocol,LocalPort
```

Sur chaque téléphone : **Réglages** → IP du PC, port `8000`, TLS activé,
certificat auto-signé accepté. L'indicateur doit passer à **Connecté**.

### Changer l'adresse ou le port

Le serveur n'a pas besoin de connaître les téléphones : il écoute sur toutes les
interfaces et chaque application se connecte à l'adresse qu'on lui a donnée.
Trois choses doivent donc concorder : **l'IP du PC sur le réseau courant**, le
**port d'écoute** et la **règle de pare-feu**.

**1. Côté serveur — adresse et port d'écoute** (`server/internal/config/config.go`) :

| Variable | Défaut | Effet |
|---|---|---|
| `HEMORA_ADDR` | `:8000` | adresse d'écoute. `:8000` = toutes les interfaces (IPv4 + IPv6), ce qu'il faut pour le Wi-Fi. `127.0.0.1:8000` n'accepte que le PC lui-même. |

```powershell
cd C:\Users\HP\Desktop\Hémora_v2\server
$env:HEMORA_ADDR=":8080"        # autre port, même comportement (toutes interfaces)
$env:HEMORA_ADDR="0.0.0.0:8080" # équivalent explicite
.\hemora-server.exe
```

Au démarrage, le serveur affiche lui-même les adresses à saisir :
`msg="accessible aux appareils du même réseau" hote=192.168.x.y port=8000`.
Si `HEMORA_ADDR` vaut `127.0.0.1:8000`, il écrit au lieu de cela
`écoute limitée à la boucle locale : les autres appareils ne peuvent pas se connecter`.

**2. Côté application (client et hôpital) — aucune recompilation nécessaire** :

Sur l'écran de connexion, bouton **« Configurer la connexion »** (ou l'icône de
réglages de la bannière) → champ **Hôte** = IP du PC, champ **Port** = port du
serveur, TLS activé, « Accepter le certificat du serveur local » activé. Le choix
est enregistré dans les préférences de l'appareil (`hemora.host` / `hemora.port`)
et réutilisé aux lancements suivants ; il suffit de le refaire quand l'IP change.

L'adresse par défaut d'un APK ne sert qu'à la première ouverture. Elle vient de
`app/lib/core/storage.dart` (`defaultServerHost`, `port = 8000`) :

```powershell
# graver 192.168.x.y comme valeur initiale (l'écran Réglages reste modifiable)
flutter build apk --release --flavor client --dart-define=HEMORA_HOST=192.168.x.y
flutter build apk --release --flavor hospital --dart-define=HEMORA_HOST=192.168.x.y
```

Un APK compilé avec une ancienne IP reste donc utilisable : on la corrige dans
Réglages au lieu de reconstruire.

**3. Pare-feu — le piège du profil réseau.** La règle ne s'applique que sur les
profils qu'elle déclare. Un partage de connexion ou un Wi-Fi public est classé
**Public** par Windows : une règle limitée à **Privé** est alors ignorée et le
téléphone reste bloqué. Vérifier :

```powershell
Get-NetConnectionProfile | Format-Table Name,InterfaceAlias,NetworkCategory
```

`NetworkCategory = Public` → élargir la règle (PowerShell **administrateur**) :

```powershell
Set-NetFirewallRule -DisplayName "Hemora serveur v2" -Profile Private,Public -Program Any
```

`-Program Any` est nécessaire si le serveur est lancé par `go run` : la règle
créée plus haut est liée au chemin de `hemora-server.exe` et ne reconnaît pas le
binaire temporaire de `go run`. Alternative sans toucher au pare-feu :
**Paramètres → Réseau et Internet → Wi-Fi → propriétés du réseau → Profil réseau
= Privé**, tant que c'est un réseau de confiance.

### Repartir d'une base propre

Arrêter le serveur, puis :

```powershell
cd C:\Users\HP\Desktop\Hémora_v2
rm -rf server/data server/certs
```

Le prochain démarrage recrée `server/data/hemora.json` et un certificat neuf.
En mode MySQL, vider la base avec `docs/schema.sql` à la place.

---

## 5. Récapitulatif

| But | Commande | Où |
|---|---|---|
| Vérifier tout le serveur | `go build ./...; go vet ./...; go test ./...` | `server/` |
| Un test serveur | `go test ./internal/server -run TestCoreBloodRequestFlow -v` | `server/` |
| Analyser l'application | `dart analyze` | `app/` |
| Tester l'application | `flutter test` | `app/` via `C:\hemora_dev` |
| Régénérer les captures | `$env:HEMORA_CAPTURES='1'; flutter test --update-goldens test\captures_test.dart` | `app/` |
| Compiler les APK | `flutter build apk --debug --flavor client` | `app/` |
| Démo, délais courts | `$env:HEMORA_TIER_WAIT="2m"; $env:HEMORA_SMS_AFTER="20s"` | `server/` |
| Téléphone par USB | `adb reverse tcp:8000 tcp:8000` | n'importe où |
| Repartir de zéro | `rm -rf server/data server/certs` | racine |

---

## 6. Ce que ces commandes ne vérifient pas

À savoir avant de répondre à une question du jury :

- **TLS réel** : le certificat est auto-signé, généré par `internal/tlscert`. Aucune
  commande ne teste une chaîne de confiance publique.
- **Passerelle SMS** : le serveur en mode démo renvoie le code au client (`outbox`).
  Aucun envoi réel n'est testé.
- **Parcours visuels** : `flutter test` couvre les trames, les conversions et la
  mise en page, pas le fait de cliquer dans chaque écran sur un téléphone. Ce
  contrôle se fait à la main, avec le scénario de `demo.md`.
- **PostgreSQL** : `docs/schema.sql` est un schéma cible. Le serveur scolaire
  persiste en JSON ; le portage `pgx` n'est pas fait et n'est donc pas testé.
- **Wi-Fi et pare-feu** : dépendent du réseau de la salle, non automatisables.
- **Multi-appareils simultanés** : prévu par le serveur (une connexion par client),
  mais seul un parcours mono-client est couvert par les tests automatisés.
