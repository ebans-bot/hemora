# Scénario de démonstration — Hémora

**Durée cible : 12 à 15 minutes.**
**Parcours principal : personnel hospitalier**, puis client donneur.
Tout est déjà semé côté serveur : aucun écran vide, aucune saisie longue.

---

## 0. Préparer la salle (5 minutes avant)

### Terminal serveur

```powershell
cd server
$env:HEMORA_TIER_WAIT="2m"
$env:HEMORA_SMS_AFTER="20s"
$env:HEMORA_APPOINTMENT_REMINDER="1h"
go run ./cmd/hemora-server
```

Pourquoi ces valeurs : le rayon s'agrandit en 2 min au lieu de 10 min, le repli SMS
part au bout de 20 s. Assez lent pour changer de compte sans perdre l'offre,
assez rapide pour voir le mécanisme.

Vérifier les lignes suivantes :

```
level=INFO msg="TLS activé" empreinte_sha256=... fichiers=certs
level=INFO msg="Hémora démarre" ... mode_demo=true donnees_initiales=demo paliers_km="[5 10 20]" attente_palier=2m0s sms_apres=20s
level=INFO msg="moteur d'alerte démarré" ... attente=2m0s
level=INFO msg="serveur Hémora à l'écoute" addr=[::]:8000 tls=true
level=INFO msg="alerte envoyée" request=req_demo_urgent tier=0 rayon_km=5 donneurs=2
```

La dernière ligne arrive au premier balayage du moteur, dans les 5 secondes.

### Application

Deux façons de lancer sur le téléphone Android.

**A. Par USB, avec `flutter run` (recommandé en salle)**

```powershell
cd app
adb reverse tcp:8000 tcp:8000   # le téléphone voit le serveur du PC sur 127.0.0.1
flutter run --flavor client     # ou --flavor hospital
```

Chaque flavor installe sa propre application (`Hémora Client` / `Hémora Hôpital`) :
les deux peuvent être présentes côte à côte sur le téléphone, avec un seul serveur.

`adb reverse` fait croire au téléphone que le serveur tourne sur lui-même : l'adresse
par défaut `127.0.0.1:8000` de l'application fonctionne sans toucher au Wi-Fi.
À refaire après chaque débranchement du câble.

**B. APK déjà compilé**

```powershell
cd app
flutter build apk --debug --flavor client    # ou --flavor hospital
adb install -r build\app\outputs\flutter-apk\app-client-debug.apk
adb reverse tcp:8000 tcp:8000
```

Puis ouvrir **Hémora** sur le téléphone.

**C. Par Wi-Fi, plusieurs appareils en même temps (scénario demandé)**

Le serveur accepte **plusieurs clients et plusieurs hôpitaux simultanément** :
une connexion par appareil, toutes sur la même base. Il faut seulement que le PC
et les téléphones soient sur le **même sous-réseau** (même box ou point d'accès).

1. Démarrer le serveur : il affiche les adresses utilisables, par exemple
   `msg="accessible aux appareils du même réseau" hote=192.168.1.10 port=8000`.
2. Autoriser le port `8000` dans le pare-feu Windows (réseau privé), une fois :

   ```powershell
   New-NetFirewallRule -DisplayName "Hemora serveur" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Private
   ```

3. Sur chaque téléphone : **Réglages** (icône `⋯` en haut de la photo, ou appui
   long sur « Hémora ») → hôte = IP du PC, port `8000`, **TLS activé**,
   **accepter le certificat auto-signé**. Le réglage est mémorisé.
4. Vérifier l'indicateur **Connecté** sur chaque appareil : ni câble ni
   `adb reverse` ne sont nécessaires.

- Émulateur Android : hôte **`10.0.2.2`**, port `8000`, TLS activé, certificat auto-signé accepté.
- Sur téléphone physique, laisser **TLS** et **accepter le certificat auto-signé** activés.

### Créer les comptes pendant la démonstration

Aucune donnée de test n'est embarquée : les comptes se créent à l'inscription.

1. **Hémora Hôpital** — numéro, nom du centre, ville. Le premier compte hôpital
   crée le centre et s'y rattache automatiquement.
2. **Hémora Client** — numéro, nom, ville, groupe sanguin.
3. Le serveur local ne passe pas par une passerelle SMS : il renvoie le code de
   vérification, affiché et pré-rempli dans l'application.
4. Le personnel supplémentaire est validé par l'hôpital depuis **Outils →
   Comptes à valider**.

### Deux appareils (recommandé)

Un téléphone par application : **Hémora Hôpital** sur l'un, **Hémora Client** sur
l'autre, tous deux reliés au même serveur **en même temps** — chacun a sa propre
connexion, le serveur n'accueille pas un seul utilisateur à la fois. On peut en
ajouter d'autres (deuxième client, deuxième hôpital) sans rien redémarrer. Avec un
seul appareil, se déconnecter depuis **Mon profil** et relancer l'autre
application : les données restent côté serveur.

---

## 1. Ouverture — le problème (1 min, sans écran)

> « Au Cameroun, il faut environ 400 000 poches de sang par an. Les familles
> cherchent elles-mêmes les donneurs, parfois en payant. Hémora relie les
> donneurs proches, les hôpitaux, les familles et les coursiers, avec une seule
> application et un serveur Go. »

---

## 2. Parcours hôpital (4 min)

**Connexion : `+237690000002` → Vérifier et entrer.**

### 2.1 Tableau de bord

1. Montrer la demande **O− critique** « Patiente maternité », statut *Recherche*.
2. Lire l'indicateur de **stock bas** : O− à 2 poches, A− à 1 poche.
3. Cloche en haut : notifications du moteur (« Alerte envoyée », « 2 donneurs
   contactés dans un rayon de 5 km »).

**Message clé :** l'hôpital voit en un écran ce qui manque et qui a été alerté.

### 2.2 Stock

Onglet **Stock** :

- O− : 2 poches, badge rouge « niveau bas » ;
- AB− : 0 poche ;
- utiliser **+** / **−** ou l'icône de modification, puis **Enregistrer** ;
- le changement est diffusé en direct aux abonnés du centre (`stock_update`).

### 2.3 Demande et moteur d'alerte

Onglet **Demandes** → ouvrir la demande critique `req_demo_urgent` :

- rayon actuel, palier, nombre de donneurs sollicités ;
- liste des offres : donneur, distance, canal (`push`, puis `sms`), statut ;
- bouton **Créer une livraison** ;
- bouton de clôture (satisfaite / annulée).

Montrer la **chronologie** : 5 km → 10 km → 20 km, puis repli SMS si personne
ne répond. C'est le cœur réseau du projet.

Puis créer une demande neuve pour la démonstration en direct :

1. bouton **Créer une demande** (ou l'icône « Nouvelle demande » du tableau de bord) ;
2. O−, **2 poches**, urgence **critique**, patient « Patiente bloc 2 » ;
3. valider : le moteur envoie les alertes immédiatement (pas d'attente de balayage).

La demande semée au démarrage peut en effet être déjà épuisée si la salle a été
préparée plusieurs minutes à l'avance : la nouvelle demande garantit que la
donneuse reçoit une offre fraîche à l'étape suivante.

### 2.4 Outils (à montrer en 60 s)

Onglet **Outils** — ne pas tout ouvrir, choisir trois preuves :

1. **Alertes épidémiques** : deux alertes en attente (mpox, paludisme) avec source
   officielle ; en valider une → elle part vers les habitants de la zone.
2. **Comptes à valider** : montrer le formulaire de validation. Pour un exemple
   complet, créer d'abord un compte coursier avec un numéro libre (par exemple
   `+237699000001`) depuis un second appareil : il reste `pending` jusqu'à
   validation par l'hôpital, puis saisir ce numéro ici et activer.
3. **QR du centre** : afficher le QR du centre (généré par le serveur), expliquer
   l'abonnement.

Mention rapide des autres outils : rendez-vous, dons et analyses, campagnes,
donneurs abonnés, livraisons, vaccinations.

---

## 3. Parcours donneuse (2 min)

**Se déconnecter → connexion `+237690000001`.**

1. **Accueil** : carte d'alerte « Besoin urgent O− » pour la demande créée à
   l'étape 2.3, avec l'hôpital et la distance.
2. **Accepter** : l'hôpital reçoit « Donneur trouvé » ; les autres donneurs
   reçoivent « Alerte annulée ». La disponibilité passe automatiquement à *non*.
3. **Mes rendez-vous** : créneau à venir (`apt_demo_next`, dans 3 jours) et
   historique du dernier don.
4. **Mes analyses** : écran verrouillé → saisir **`1234`** → trois résultats
   (VIH, hépatites, syphilis, paludisme) et taux d'hémoglobine.
   Insister : le soignant voit tout, le donneur doit prouver son identité.

Basculer sur l'appareil hôpital : la notification « Donneur trouvé » est arrivée
en direct, sans rafraîchir.

---

## 4. Parcours coursier et famille (3 min)

### 4.1 La famille demande du sang

**Se déconnecter → connexion `+237690000004` (Famille Atangana).**

1. **Accueil** → **Demander du sang**.
2. Groupe O+, 1 poche, urgence *urgente*, hôpital **Hôpital Central**, note
   « Enfant en chirurgie ».
3. La demande apparaît dans **Accueil**, statut *Recherche*.

### 4.2 L'hôpital confie la poche

Retour hôpital (`+237690000002`) → **Demandes** → ouvrir la demande de la famille
→ **Créer une livraison** :

- coursier : **Serge Mbarga** ;
- destination : « Pavillon pédiatrie, Hôpital Central » ;
- valider.

### 4.3 Le coursier livre

**Connexion `+237690000003`.**

1. **Mes missions** : la mission apparaît avec le statut *Assignée*.
2. Ouvrir la mission → **Prendre en charge la poche** → **Démarrer la route**
   → **Confirmer la livraison**.
3. **Partager ma position** envoie un point GPS horodaté au serveur ; le trajet
   s'affiche dans la fiche de livraison.

### 4.4 La famille suit en direct

**Connexion `+237690000004`** → onglet **Livraisons** : statut, coursier,
destination, heure de livraison. L'écran se met à jour par événement
(`delivery_status`), sans bouton actualiser.

---

## 5. Santé communautaire (2 min)

**Connexion `+237690000006` (Clarisse Mballa).**

1. **Mes enfants** : Kevin, 14 mois, vaccins BCG et Penta administrés.
2. Rappel à venir : « 2e dose de Penta dans 12 jours ».
3. **Apprendre** :
   - campagnes de dépistage (drépanocytose, vaccination, collecte) ;
   - quiz « Don de sang et éligibilité » et « Prévention des épidémies »,
     avec correction et explication ;
   - formations « Les bases du don de sang » et « Prévenir le choléra au
     village » → attestation générée avec une référence ;
   - alertes épidémiques publiées (choléra, rougeole).

**Message clé :** Hémora ne sert pas seulement à trouver du sang ; c'est un canal
de santé communautaire validé par les soignants.

---

## 6. Clôture technique (1 min)

- **Réseau** : TCP + TLS, trames de 4 octets + JSON, 8 messages d'erreur normalisés.
- **Serveur** : Go standard library uniquement, `hub` pour le temps réel,
  `engine` pour les paliers, `store` pour la persistance.
- **Application** : deux applications Flutter (client, hôpital) issues du même
  code, `ChangeNotifier` + flux d'événements, aucun gestionnaire d'état externe.
- **Qualité** : `go test ./...` et `flutter test` passent ; `flutter analyze` est propre.
- **Production** : schéma PostgreSQL fourni, passerelle SMS réelle, certificat
  signé, `HEMORA_DEV=false`.

---

## 7. Plan B

| Problème | Solution |
|---|---|
| Aucune alerte visible côté donneuse | L'offre a peut-être expiré (paliers). Créer une nouvelle demande O− depuis l'hôpital et répondre dans les 2 min. |
| Demande déjà « épuisée » | Redémarrer avec `HEMORA_TIER_WAIT=10m`, ou créer une demande neuve. |
| Donneuse indisponible | Utiliser `+237690000106` (O−, Yaoundé) ou `+237690000104` (O+). |
| Connexion refusée | Vérifier `10.0.2.2` (émulateur) / IP LAN (téléphone), TLS activé, serveur démarré, pare-feu. |
| Certificat refusé | Laisser « Accepter le certificat auto-signé » activé en démo. |
| Données incohérentes après plusieurs essais | Arrêter le serveur, supprimer `server/data` et `server/certs`, relancer. |

### Remise à zéro avant le jury

```powershell
# serveur arrêté
Remove-Item -Recurse -Force server\data, server\certs
go run ./cmd/hemora-server
```

Le jeu de démonstration est recréé à l'identique et `req_demo_urgent` repart en
recherche.

---

## 8. Check-list finale

- [ ] Serveur démarré, ligne « alerte envoyée » visible.
- [ ] Application connectée à la bonne adresse, TLS accepté.
- [ ] Les six comptes répondent (code pré-rempli).
- [ ] Le mot de passe `1234` est connu pour les analyses.
- [ ] Un second appareil est prêt, ou la déconnexion est répétée sans hésiter.
- [ ] Le volume du téléphone est suffisant pour les notifications.
- [ ] `docs/schema.sql` et `docs/protocole.md` sont ouverts dans un onglet pour les questions.

---

## 9. Serveur de test avec de vraies données

Le serveur démarre avec `HEMORA_SEED=none` : aucune donnée initiale, aucun
compte, aucun donneur, aucun contenu simulé. Les QR sont générés au premier
besoin depuis l'écran **Outils → QR du centre**.

```powershell
cd server
$env:HEMORA_SEED="none"   # valeur par défaut
go run ./cmd/hemora-server
```

La démonstration saisit donc tout elle-même : comptes des deux applications,
groupe sanguin et ville du client, premier centre de santé créé par le compte
hôpital.

| Application | Activation |
|---|---|
| **Hémora Hôpital** | le **premier** compte hôpital crée son centre et y est rattaché ; les suivants passent par **Outils → Comptes à valider** |
| **Hémora Client** | actif dès l'inscription (groupe sanguin et ville) |

Tant que le fichier `server/data/hemora.json` existe, `HEMORA_SEED` est ignoré :
supprimer `server/data` pour repartir d'une base neuve.
