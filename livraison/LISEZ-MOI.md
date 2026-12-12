# Hémora — livraison pour la démonstration

Deux applications, un seul serveur : **Hémora Client** (`client`) et
**Hémora Hôpital** (`hospital`).

```text
livraison/
├── android/
│   ├── Hemora-Client.apk      application client (Android)
│   └── Hemora-Hopital.apk     application hôpital (Android)
├── windows/
│   ├── client/                Hémora Client (Windows)
│   └── hopital/               Hémora Hôpital (Windows)
└── LISEZ-MOI.md               ce fichier
```

Les APK sont des builds **release** signés avec la clé de debug : ils s'installent
sur un téléphone, mais Android affiche « application inconnue » et Play Protect
peut demander une confirmation (choisir « Installer quand même »).

## 1. Démarrer le serveur d'abord

Sur le PC qui sert de serveur :

```bash
cd server
./hemora-server.exe
```

Le serveur écoute sur le port **8000** (TCP + TLS) et affiche son IP LAN :
`msg="accessible aux appareils du même réseau"`.

Si le pare-feu Windows pose une question, autoriser le port 8000 en TCP. Pour la
base vide de la démonstration, laisser la valeur par défaut `HEMORA_SEED=none`.

## 2. Installer sur Android

**Par USB (recommandé) :** brancher le téléphone, accepter le débogage USB,
puis depuis la racine du projet :

```bash
C:/Users/HP/AppData/Local/Android/Sdk/platform-tools/adb.exe install -r livraison/android/Hemora-Client.apk
C:/Users/HP/AppData/Local/Android/Sdk/platform-tools/adb.exe install -r livraison/android/Hemora-Hopital.apk
```

Vérifier le téléphone vu par le PC :

```bash
C:/Users/HP/AppData/Local/Android/Sdk/platform-tools/adb.exe devices
```

`adb` est aussi dans le `PATH` : `adb install -r livraison/android/Hemora-Client.apk`.

**Sans câble :** copier le ou les `.apk` sur le téléphone (câble, Drive, Bluetooth),
ouvrir le fichier avec l'explorateur, autoriser « Installer des applications
inconnues » pour cette source, puis installer.

Les deux applications peuvent être installées **en même temps** : identifiants
distincts `cm.hemora.hemora_app.client` et `cm.hemora.hemora_app.hospital`.

**Désinstaller :**

```bash
adb uninstall cm.hemora.hemora_app.client
adb uninstall cm.hemora.hemora_app.hospital
```

## 3. Installer sur Windows

L'exécutable a besoin de **tout son dossier** (`data\`, `flutter_windows.dll`,
`dartjni.dll`, `hemora-client.exe`). Ne pas déplacer le `.exe` seul.

`hemora-client.exe` est le **client Go** : il ouvre la connexion TCP/TLS et
parle le protocole. L'interface Flutter le lance au démarrage et lui transmet
les demandes. S'il manque, l'application affiche « Client Go introuvable :
hemora-client.exe doit se trouver à côté de l'application. »

**Lancer :**

```bash
cd livraison/windows/client
./hemora_app.exe
```

```bash
cd livraison/windows/hopital
./hemora_app.exe
```

Ou double-clic sur `hemora_app.exe` dans l'explorateur. Les deux fenêtres peuvent
tourner en même temps.

**Raccourci sur le Bureau :** clic droit sur `hemora_app.exe` → « Envoyer vers »
→ « Bureau (créer un raccourci) », puis renommer le raccourci en
« Hémora Client » ou « Hémora Hôpital ».

Les APK et les builds Windows ont été compilés sans code de démonstration
embarqué ; les comptes se créent dans l'application.

## 4. Réglages dans l'application

Ouvrir les **Réglages** par l'icône `⋯` en haut à droite de l'écran de connexion.

| Support | Hôte | Port | TLS |
|---|---|---|---|
| Windows (même PC que le serveur) | `127.0.0.1` | `8000` | activé, certificat auto-signé accepté |
| Téléphone réel | IP LAN du PC | `8000` | activé, certificat auto-signé accepté |
| Émulateur Android | `10.0.2.2` | `8000` | activé |

Le téléphone et le PC doivent être sur le **même Wi-Fi**, et le pare-feu doit
laisser passer le port 8000.

## 5. Rappel des rôles

| Application | Rôle | Ce qu'elle fait |
|---|---|---|
| Hémora Client | donneur | alertes des centres proches, dons, propositions |
| Hémora Hôpital | centre de santé | stock, demandes, propositions reçues, résultats |

Un compte du mauvais type est refusé à la connexion : utiliser la bonne
application pour chaque compte.
