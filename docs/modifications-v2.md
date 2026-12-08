# Hémora v2 — modifications arrêtées

> Statut : **arrêté le 14 novembre 2026**, **D2 révisée le 14 novembre 2026**
> (le client peut adresser une proposition à un hôpital). Document de référence :
> le code, le README et la démonstration doivent s'y conformer. Toute nouvelle
> modification passe par une décision supplémentaire (D9, D10…) ajoutée ici.

---

## 1. Pourquoi ces modifications

La v1 servait quatre rôles (donneur, hôpital, patient, coursier). Le cadrage
retenu réduit le produit à **deux acteurs** — le client et l'hôpital — et
supprime la logistique. Ce n'est pas un appauvrissement : c'est un recentrage
sur le problème réel.

Les chiffres qui justifient ce recentrage :

| Fait | Valeur | Source |
|---|---|---|
| Besoin national annuel | ~400 000 poches | CNTS, 2025 |
| Poches collectées en 2025 | 186 500 (47 % de couverture) | CNTS, 2025 |
| Déficit annuel | > 200 000 poches | CNTS, 2025 |
| Part des dons familiaux de remplacement | > 90 % | Politique nationale de transfusion sanguine |
| Part des dons volontaires | ~2 % | idem |
| Fidélisation des donneurs | faible | idem |
| Couverture par région | Centre/Littoral/Est ~60 %, Sud/Nord/Extrême-Nord < 30 % | CNTS, 2025 |

Conclusion : le déficit ne se comble pas avec des alertes d'urgence, mais avec
une **relation suivie entre un donneur et un hôpital** (abonnement, campagnes
ciblées, rappel d'éligibilité, fidélisation). C'est le cœur de la v2.

---

## 2. Décisions

### D1 — Deux rôles seulement : `client` et `hospital`

- `user_role` devient `('client','hospital')` dans le schéma MySQL.
- Le rôle `courier` et le rôle `patient` disparaissent.
- Les permissions du protocole, les tests et l'écran de connexion suivent :
  **deux rôles**, et plus aucun choix à la connexion (voir D9).

### D2 — Le client est un donneur potentiel qui peut proposer à un centre de santé

Le client :
- s'inscrit avec son téléphone, déclare groupe sanguin, date de naissance, poids,
  ville, position ;
- déclare sa **disponibilité** et suit son **compte à rebours d'éligibilité** ;
- **s'abonne** à un hôpital via son QR ;
- reçoit les **alertes** de l'hôpital et les **invitations aux campagnes** ;
- **réserve un rendez-vous** et **répond** aux sollicitations ;
- **adresse une proposition à un hôpital enregistré dans l'application**, au moyen
  d'un **formulaire** (voir plus bas) ;
- consulte ses **dons** et ses **résultats d'analyses** (verrouillés par mot de passe) ;
- suit ses **enfants, vaccins et rappels** (module mère-enfant) ;
- consulte **quiz, formations et attestations**, les **campagnes** et les
  **alertes épidémiques**.

**Le client prend l'initiative : la proposition.** C'est ce qui distingue la v2
d'un simple système d'alertes, et ce qui répond au déficit camerounais (plus de
90 % de dons familiaux, donneurs volontaires qui ne reviennent pas). Le client
remplit un formulaire qu'il envoie à un hôpital de son choix :

| Type de proposition | Champs du formulaire | Suite côté hôpital |
|---|---|---|
| **Proposition de don** | hôpital destinataire, groupe sanguin, date souhaitée, créneau préféré, message libre | l'hôpital accepte (et fixe le créneau), ou refuse avec un motif |
| **Proposition de collecte** | hôpital destinataire, zone ou lieu, date souhaitée, nombre de participants estimé, message libre | l'hôpital accepte (et crée la campagne), ou refuse avec un motif |

Règles de la proposition :
- elle est **toujours validée par l'hôpital avant tout rendez-vous** : une
  proposition acceptée devient un rendez-vous planifié, une proposition refusée
  porte un motif ;
- le client suit l'**état de ses propositions** (envoyée, acceptée, refusée,
  annulée) et peut annuler une proposition encore en attente ;
- l'hôpital ne voit que les propositions qui lui sont adressées.

Ce que le client **ne peut pas** faire : créer une **demande de sang**. La demande
reste un acte hospitalier — c'est l'hôpital qui la crée, et c'est l'hôpital qui
**enregistre le don** reçu. L'application met en relation et organise la collecte ;
elle ne remplace pas l'acte médical.

### D3 — Suppression complète du module livraison

Retirés du produit :
- écrans : missions coursier, livraisons patient, livraisons hôpital, détail et
  création de livraison ;
- messages de protocole : `delivery_update`, missions, positions GPS ;
- code serveur : `handlers_delivery`, `store/deliveries.go`, positions coursier ;
- base : tables `deliveries` et `courier_positions`, type `delivery_status` ;
- statuts de livraison dans les parcours (`assigned`, `picked_up`, `in_transit`,
  `delivered`, `cancelled`).

Le parcours d'une poche se termine désormais à **l'enregistrement du don** par
l'hôpital.

### D4 — Base de données : MySQL / MariaDB via WampServer

- Schéma cible : `docs/schema.sql` (MySQL, InnoDB, utf8mb4), consultable par le
  professeur dans **phpMyAdmin**.
- Le serveur Go persiste dans MySQL ; le fichier `server/data/hemora.json`
  disparaît.
- Ce qui est **hors périmètre** de cette décision : `pubspec.yaml`, dépôt git,
  licence, guide de contribution, régénération des captures. Non demandés, non
  modifiés.

### D5 — Périmètre fonctionnel conservé

Sans changement de logique métier : authentification téléphone + code SMS,
moteur d'alerte à rayon croissant 5/10/20 km avec repli SMS, stock par groupe,
rendez-vous, dons, analyses protégées, campagnes, quiz et formations,
attestations, alertes épidémiques avec file de validation, module mère-enfant,
notifications. S'y ajoute le
parcours de **proposition** décrit en D2 (don et collecte, validation
hospitalière obligatoire).

### D6 — Carte des écrans : 17, réparties 9 / 8

**Espace client**

| # | Écran | Contenu |
|---|---|---|
| 1 | Accueil | éligibilité (compte à rebours), alertes en cours, prochaine campagne de mon hôpital, mes propositions en attente |
| 2 | Proposer | **formulaire de proposition de don ou de collecte** envoyé à un hôpital, et liste de mes propositions avec leur état (envoyée, acceptée, refusée, annulée) |
| 3 | Alertes | alertes reçues, accepter / refuser, état de la demande |
| 4 | Campagnes & rendez-vous | campagnes de l'hôpital abonné, réservation, mes rendez-vous |
| 5 | Mon profil donneur | groupe, rh, poids, ville, position, disponibilité, hôpital d'abonnement |
| 6 | Mes dons & analyses | historique des dons, résultats verrouillés par mot de passe |
| 7 | Enfants & vaccins | enfants rattachés, vaccinations, rappels (mère-enfant) |
| 8 | Apprendre | quiz, formations, attestations |
| 9 | Notifications | flux unifié, badges de non-lus |

**Espace hôpital**

| # | Écran | Contenu |
|---|---|---|
| 1 | Tableau de bord | KPI (voir D7), dont le nombre de propositions en attente |
| 2 | Stock | poches par groupe, niveaux bas, mise à jour |
| 3 | Demandes & alertes | créer une demande, suivre les paliers, clôturer |
| 4 | Rendez-vous & dons | **propositions de don à valider** (accepter/refuser), planning, enregistrement d'un don, saisie des analyses |
| 5 | Abonnés & QR | base des clients abonnés, jeton QR, codes d'affiche |
| 6 | Campagnes | **propositions de collecte à valider**, création et suivi d'une campagne |
| 7 | Contenu & épidémies | quiz et formations publiés, file de validation des alertes |
| 8 | Comptes à valider | validation des comptes hôpital et des abonnements en attente |

### D7 — Indicateurs du tableau de bord hôpital

Ce que l'hôpital doit voir en ouvrant l'application :

- **Dons reçus** par mois, total et par groupe sanguin ;
- **Abonnés** : nombre total, nouveaux du mois ;
- **Taux de retour** : part des abonnés ayant donné plus d'une fois — l'indicateur
  de fidélisation mis en avant par les données CNTS ;
- **Campagnes** : actives, participants, poches collectées ;
- **Stock** : poches par groupe, alertes de niveau bas ;
- **Demandes en cours** : palier de rayon atteint, réponses reçues ;
- **Propositions** : reçues, en attente, acceptées, refusées ;
- **Comptes en attente** de validation.

Ces indicateurs sont exposés par des vues SQL (`hospital_kpis`,
`donor_retention`) **et** par un message de protocole dédié, pour que le
professeur les retrouve dans phpMyAdmin et dans l'app.

### D8 — Documentation

`README.md`, `docs/protocole.md` et `docs/demo.md` sont mis à jour :
PostgreSQL → MySQL, procédure d'import phpMyAdmin, rôles, carte des écrans, jeu
de démonstration à deux acteurs, KPI. `docs/schema.sql` est régénéré en
conséquence.

### D9 — Deux applications : `Hémora Client` et `Hémora Hôpital`

- Un seul code Flutter, deux applications installées : flavors Android `client`
  et `hospital` (`applicationIdSuffix`, libellé et nom d'application distincts).
- Le rôle vient du build (`FLUTTER_APP_FLAVOR`, lu par `lib/app_role.dart`) :
  plus de choix « je suis… » sur l'écran de connexion. L'application cliente
  n'ouvre qu'un compte client, l'application hôpital qu'un compte hôpital ; un
  compte de l'autre acteur est refusé avec le nom de l'application à ouvrir.
- Même serveur, même base MySQL : les deux comptes sont créés lors de la
  démonstration. Sur une base neuve, le premier compte hôpital crée son centre
  et y est rattaché automatiquement.
- Aucune donnée de test dans l'application : plus de comptes d'exemple, plus de
  « mode présentation », plus de carnet `chl_demo`, plus de mot de passe de
  démonstration. Le serveur démarre avec `HEMORA_SEED=none`.

---

## 3. Impacts techniques précis

| Zone | Impact |
|---|---|
| `docs/schema.sql` | `user_role` à 2 valeurs ; suppression `deliveries`, `courier_positions` ; ajout des vues KPI |
| `server/internal/model` | suppression `Delivery`, `CourierPosition` ; rôles `client`/`hospital` |
| `server/internal/store` | suppression de `deliveries.go` ; `ListCouriers`, `CreateDelivery`, `AddPosition`, `PositionsOf`, `UpdateDeliveryStatus` retirés ; ajout de `proposals.go` (création, liste client, file hôpital, décision) |
| `docs/schema.sql` — nouvelle table | `proposals` : `id`, `client_id`, `hospital_id`, `kind` (`donation` \| `campaign`), `status` (`pending` \| `accepted` \| `refused` \| `cancelled`), champs du formulaire, `decided_by`, `decided_at`, `decision_note` |
| `server/internal/server` | suppression de `handlers_delivery.go` et des routes associées |
| `server/internal/api` | suppression des DTO de livraison ; ajout des DTO de proposition (`proposal_create`, `proposal_decide`) |
| `server/internal/engine` | aucune logique de livraison à retirer ; notifications adaptées |
| `server/internal/store/seed.go` | jeu de démo à deux acteurs, sans coursier ni livraison |
| `app/lib/screens/courier/` | dossier supprimé |
| `app/lib/screens/patient/patient_deliveries.dart` | supprimé |
| `app/lib/screens/hospital/hospital_deliveries.dart` | supprimé |
| `app/lib/screens/shared/delivery_*.dart` | supprimés |
| `app/lib/screens/shared/request_create_dialog.dart` | réservé à l'hôpital (le client ne crée pas de demande) |
| `app/lib/screens/client/client_propose.dart` | **nouveau** : formulaire de proposition (don / collecte) + suivi des propositions |
| `app/lib/screens/hospital/hospital_proposals.dart` | **nouveau** : file des propositions reçues, acceptation avec créneau ou refus motivé |
| `app/lib/screens/home_shell.dart` | deux barres d'onglets au lieu de quatre |
| `app/lib/screens/login_screen.dart` | deux rôles proposés |
| `app/lib/core/theme.dart` | cohérence visuelle conservée, finitions |
| Tests Go | tests serveur et seed adaptés aux deux rôles |

---

## 4. Critères d'acceptation

1. Un compte ne peut être que `client` ou `hospital` ; aucun écran, message ou
   table ne référence coursier, patient ou livraison.
2. La base MySQL contient les données de démonstration à deux acteurs et se
   consulte intégralement dans phpMyAdmin.
3. Le tableau de bord hôpital affiche les sept indicateurs de D7, cohérents avec
   les lignes présentes en base.
4. Le moteur d'alerte fonctionne à l'identique : paliers 5/10/20 km, repli SMS,
   annulation des offres non retenues.
5. `go build`, `go vet`, `go test` et `dart analyze` passent sans erreur.
6. L'application se lance sur le téléphone Android par USB (`adb reverse`) et les
   deux parcours sont démontrables de bout en bout.
7. Le parcours de proposition fonctionne de bout en bout : formulaire client →
   file hôpital → acceptation (création du rendez-vous ou de la campagne) ou
   refus motivé → état visible côté client.
8. Le README décrit exactement ce que fait le code — aucune promesse non tenue.

---

## 5. Hors périmètre (non demandé, non modifié)

- `pubspec.yaml` (description et version) ;
- initialisation d'un dépôt git, licence, guide de contribution ;
- régénération de `docs/captures/index.html` ;
- toute nouvelle fonctionnalité non listée en D5.
