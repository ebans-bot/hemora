# Hémora

> Application mobile qui relie donneurs de sang, hôpitaux, patients et coursiers au Cameroun, pour trouver du sang plus vite quand chaque minute compte.

**Statut :** brainstorming terminé, développement à démarrer
**Cadre :** projet scolaire d'abord, lancement réel ensuite
**Équipe :** 3 personnes, niveau expert en Go. Le professeur impose Go pour le serveur et accepte Flutter pour l'interface
**Durée de la version scolaire :** moins d'un mois, selon le temps libre de chacun, avec trois repères fixes (voir Planning)

---

## 1. Le problème

Au Cameroun, le sang manque dans les hôpitaux et les familles doivent le chercher elles-mêmes.

- Le pays a besoin d'environ **400 000 poches de sang par an** pour ses hôpitaux.
- Le don est censé être **bénévole et gratuit**, mais **le patient paie la poche** : environ **18 000 FCFA** dans l'hôpital cité par la presse, avec parfois deux donneurs à présenter, alors que son coût réel serait d'environ 60 000 FCFA (l'État subventionne le reste). Dans l'Adamaoua, la poche a atteint 25 000 FCFA en 2016.
- Un **marché informel de donneurs** existe : les familles paient souvent des donneurs de remplacement entre 6 000 et 10 000 FCFA. Un témoignage recueilli à Yaoundé parle de 7 500 FCFA par donneur pour l'opération d'une mère à l'Hôpital central.
- La demande n'est couverte qu'à environ **42,5 %**.
- En mars 2026, l'**Hôpital régional de Bafoussam** a annoncé l'épuisement critique de ses réserves, ce qui a fait reporter des interventions vitales.
- À la banque de sang du CHU de Yaoundé, environ **74,5 % des donneurs sont des proches du patient** (dons de remplacement). Très peu viennent de donneurs volontaires réguliers.
- Des familles parcourent des kilomètres à la recherche d'un donneur compatible pour une urgence.

**Santé de la mère et de l'enfant (module associé) :**
- Le pays compte **168 226 enfants « zéro dose »** (estimation 2024), c'est-à-dire sans aucun vaccin de routine.
- Selon l'UNICEF, la couverture vaccinale est d'environ **82,5 %** et environ **3 millions d'enfants** n'ont pas terminé leur calendrier.
- Le ratio de mortalité maternelle est passé de **180 à 138 pour 100 000 naissances vivantes** (premier trimestre 2024 comparé à 2025), une baisse qui laisse un niveau encore élevé.

**Objectif de l'application :** savoir où se trouve le sang, joindre vite des donneurs compatibles proches, et suivre l'acheminement de la poche jusqu'au patient.

## 2. Inspirations

| Projet | Pays | Idée retenue |
|---|---|---|
| **LifeBank** | Nigeria | Inventaire central des banques de sang, livraison par coursiers suivis sur carte, application séparée pour les donneurs, commande aussi par appel ou SMS |
| **MoJa** | Ghana | Inciter les donneurs avec un accès gratuit à des conseils et services de santé, avec une fonction SMS pour les téléphones sans internet |
| **Ushahidi** | Kenya | Signalements partagés sur une carte commune |
| **M-Pesa** | Kenya | Fonctionner sur des téléphones simples et peu chers |

Une étude sud-africaine recommande de **fidéliser les donneurs existants** plutôt que de toujours en chercher de nouveaux. Les effets des jeux et classements sur le don de sang ne sont pas démontrés, c'est pourquoi ils ne font pas partie de la version 1.

## 3. Décisions validées

Ces points ont été choisis par l'équipe pendant le brainstorming.

### Cadre
- Nom de l'application : **Hémora** (nom inventé : hémo, le sang, et une sonorité douce). Disponibilité à vérifier sur le Play Store, les réseaux sociaux et auprès de l'OAPI
- Projet scolaire, puis lancement réel
- Langages : **Go (golang) pour le serveur**, imposé par le professeur, et **Flutter pour l'interface mobile**, avec l'accord du professeur
- Connexion au serveur : **TCP** (protocole à confirmer, voir section 4)
- Équipe de **3 personnes**, moins d'un mois
- Travail selon le temps libre de chacun, avec **trois repères fixes** (section 9)
- **Un seul hôpital** au départ
- **Données simulées** pour la version scolaire, puis recherche de contacts réels (hôpital, association)

### Utilisateurs servis
Donneurs, patients et familles, personnel hospitalier, coursiers, grand public (campagnes de santé).

**Premier client : le personnel de santé.** C'est lui qui utilise l'application tous les jours et qu'il faut convaincre en premier. L'application hôpital est donc la priorité n°1 de la démonstration.

### Fonctionnalités de la version scolaire
1. Stock de sang en temps réel
2. Demande urgente envoyée aux donneurs proches
3. **Don à tout moment** : le donneur choisit un centre et un créneau, avec rendez-vous et rappels
4. Suivi de livraison avec carte et position GPS du coursier
5. **Abonnement à un centre médical par code QR** (le donneur peut s'abonner à plusieurs centres)
6. **Campagnes de santé et de dépistage** publiées par les hôpitaux, ciblées par thème et par catégorie de personnes (enfants, nourrissons, adultes, etc.)
7. **Dépistage gratuit** offert par l'hôpital aux donneurs abonnés qui donnent leur sang via l'application
8. **Mini-formations de santé** : leçon courte, quiz et attestation de suivi (les quiz de la section 5 en font partie)
9. **Alertes épidémiques par zone géographique**, avec images, alimentées **automatiquement depuis des sources officielles** (notification sur l'évolution d'une épidémie ou d'une pandémie selon la zone)
10. **Espace dédié à chaque hôpital** : ses spécialités, ses formations, son recrutement et ses programmes
11. **Module santé mère-enfant** : carnet de vaccination numérique, rappels de rendez-vous, campagnes et alertes par zone (voir section 5)

### Règles choisies
- **Alerte aux donneurs :** rayon qui s'agrandit si personne ne répond
- **Canaux d'alerte :** notification push, avec **SMS de secours**
- **Connexion :** numéro de téléphone + code reçu par SMS
- **Données de santé :** ce sont les résultats des tests faits par l'hôpital avant le don
- **Affichage au donneur :** tous les résultats, y compris le dépistage, avec une option pour **masquer ses analyses par mot de passe**
- **Saisie des données médicales :** réservée au **personnel de l'hôpital**
- **Comptes :** les comptes hospitaliers et coursiers sont **validés** avant utilisation
- **Carte :** **OpenStreetMap** (gratuit)
- **Position du coursier :** position réelle sur téléphone
- **Don à tout moment :** le donneur peut réserver quand il veut. Pour le délai minimum entre deux dons : **avertissement dans l'application** si le créneau est trop tôt, **et décision finale de l'hôpital** le jour du don
- **Gestion des donneurs par l'hôpital :** le centre affiche un **code QR**. Le donneur le scanne pour s'abonner, et l'hôpital gère alors sa liste d'abonnés. Un donneur peut s'abonner à plusieurs centres
- **Récompense :** le dépistage gratuit est proposé par l'hôpital, jamais de paiement en argent (le don reste volontaire et non rémunéré)
- **Campagnes :** ciblées **par thème et par catégorie de personnes**
- **Quiz de santé :** dans la version scolaire, en version simple (voir section 5)
- **Mini-formation :** leçon courte + quiz + **attestation de suivi Hémora** (sans valeur officielle tant qu'une autorité de santé ne la valide pas)
- **Alertes épidémiques :** récupération **automatique** depuis des sources officielles, rattachée à une zone géographique, avec image et source citée

## 4. Recommandations à confirmer

Ces points ont été proposés mais ne sont pas encore tranchés par l'équipe.

| Sujet | Recommandation | Raison |
|---|---|---|
| Structure | **Une seule application Flutter avec trois rôles** (donneur, hôpital, coursier) | Un seul code à maintenir à 3 personnes, une installation pour la démo |
| Serveur et protocole | **Serveur Go en TCP + TLS** : une connexion persistante par client, messages JSON précédés de leur longueur (type, identifiant de requête, données). Base PostgreSQL. Images servies à part en HTTPS | Un seul protocole à écrire, bon pour le temps réel, et il montre la couche réseau. À confirmer par l'équipe |
| Alertes épidémiques | **Collecte automatique, puis file de validation** par le personnel de santé avant l'envoi | Une fausse alerte peut créer la panique, et beaucoup de sources n'ont pas de format structuré |
| Espace dédié de l'hôpital | **Version scolaire : fiche de l'hôpital** (présentation, spécialités, programmes, campagnes). **Recrutement et formations professionnelles : version 2** | Les offres d'emploi demandent modération, candidatures et vérification, ce qui ajoute beaucoup de travail |
| Module santé mère-enfant | **Tranche minimale en version scolaire** (fiche de vaccination et rappels). Le reste en version 2 | Données d'enfants très sensibles, et il faut un partenaire officiel (programme national de vaccination) |
| Position GPS en démo | Prévoir une **position simulée de secours** | La démo ne doit pas dépendre du signal ni des autorisations d'un téléphone |
| Annonce des résultats sensibles | Ajouter un **écran d'avertissement** avant l'affichage d'un résultat de dépistage, avec un contact de soutien en cas de résultat positif | Éviter un choc brutal sans accompagnement |
| Ordre de coupe si le temps manque | **À décider au repère de la semaine 2**, selon l'avancement réel | L'équipe a préféré travailler selon son temps libre |

## 5. Rôles et fonctions

### Donneur
- Inscription par téléphone et code SMS
- Profil : groupe sanguin, rhésus, historique des dons
- Consultation de ses résultats de tests, avec masquage par mot de passe
- Réception des alertes d'urgence (push, puis SMS de secours)
- Réponse à une alerte : « Je peux venir » ou « Indisponible »
- Rendez-vous de don et rappels
- Abonnement à un ou plusieurs centres en scannant leur code QR
- Don à tout moment : choix du centre et du créneau, avec avertissement si le délai minimum n'est pas respecté
- Consultation des campagnes de dépistage et de santé publique
- Quiz de santé selon ses thèmes choisis

### Personnel hospitalier
- Saisie des résultats de tests après chaque don (réservée à ce rôle)
- Gestion du stock par groupe sanguin
- Création d'une demande urgente (groupe, quantité, degré d'urgence)
- Suivi de la demande, des réponses des donneurs et de la livraison
- Affichage du code QR du centre et gestion de la liste des donneurs abonnés
- Validation de l'aptitude le jour du don (décision finale)
- Création de campagnes de dépistage et de santé publique : thème, public ciblé, dates, conditions de gratuité
- Gestion de l'**espace dédié de l'hôpital** : présentation, spécialités, formations, recrutement, programmes
- Saisie des vaccinations et des consultations de l'enfant (module santé mère-enfant)

### Patient ou famille
- Demande de sang et suivi de son état

### Parent ou tuteur (module santé mère-enfant)
- Création du profil d'un enfant, avec **consentement du parent**
- Abonnement à un centre de santé par code QR
- Consultation du carnet de vaccination de l'enfant
- Rappels des prochains rendez-vous de vaccination (notification et SMS de secours)
- Alertes de campagnes de vaccination et d'épidémies de sa zone

### Grand public
- Consultation des campagnes de santé et de dépistage, par thème et catégorie (enfants, nourrissons, adultes, etc.)
- Quiz de santé
- Consultation de l'espace dédié des hôpitaux

**Quiz de santé, version simple :** une banque de questions écrites par l'équipe, 3 à 5 thèmes au choix du donneur (par exemple nutrition, paludisme, don de sang), correction expliquée. Le contenu doit être **relu par un professionnel de santé** avant diffusion.

### Espace dédié de l'hôpital
Chaque hôpital validé dispose de sa propre page dans l'application, gérée par son personnel :
- **Présentation** et coordonnées du centre, code QR d'abonnement
- **Spécialités** proposées
- **Formations** (par exemple pour le personnel de santé)
- **Recrutement** : offres d'emploi ou de stage
- **Programmes** (la suite de cette ligne manque dans les notes manuscrites, à compléter par l'équipe)
- Campagnes de dépistage et de santé publique du centre

### Module santé mère-enfant
Extension d'Hémora qui réutilise ce qui existe déjà : abonnement par QR code, comptes d'hôpitaux validés, campagnes ciblées par catégorie (nourrissons, enfants, adultes) et alertes par zone.
- Le **centre de santé** saisit les vaccinations, le **parent** les consulte
- **Rappels** automatiques avant chaque rendez-vous
- **Campagnes de vaccination** et alertes (par exemple rougeole) selon la zone
- **Tranche minimale pour la version scolaire :** fiche de vaccination simple et rappels. Le reste (suivi de grossesse, rattrapage des enfants « zéro dose » avec les agents communautaires) vient ensuite
- Le vrai partenaire du module est le **programme national de vaccination**

### Mini-formations
- Parcours courts par thème (nutrition, paludisme, don de sang, épidémies, etc.)
- Chaque leçon : texte court, image, puis quiz
- À la fin : **attestation de suivi** téléchargeable
- Contenu issu de sources reconnues (OMS, ministère de la Santé) et **relu par un professionnel de santé**. Un modèle de référence : le cours court de préparation à Ebola de HealthLearn. Ne pas copier son contenu : le lier ou demander l'autorisation

**Rôle d'un LLM dans la création du contenu** (aide à la rédaction seulement) :
- Un LLM peut proposer des **brouillons de questions** à partir de documents officiels (OMS, ministère de la Santé).
- Chaque question est **comparée à une source citée**, parce qu'un LLM peut se tromper avec assurance sur des seuils, des délais ou des définitions de cas.
- **Un professionnel de santé valide** chaque question avant diffusion.
- **Pas de contenu médical généré en direct dans l'application** : quiz, formations et alertes sont des contenus fixes, relus et approuvés.

**Format des quiz** (inspiré du style des petites formations HealthLearn, sans reprendre leur contenu) :
- **Une question par écran**, légère à charger
- **Barre de progression** en haut
- **Questions en situation réelle**, avec mots clés en gras (par exemple « ne correspond PAS »)
- Gros bouton **Suivant** facile à toucher
- **Explication courte après chaque réponse**
- **Drapeau de signalement** : l'utilisateur signale une question douteuse, qui est envoyée au personnel de santé qui gère le contenu
- **Score final et attestation de suivi**

**Thèmes choisis :** don de sang et éligibilité, prévention des épidémies (Ebola, choléra, etc.), santé de la mère et de l'enfant, hygiène et paludisme.
**Recommandation à confirmer :** commencer par deux thèmes (don de sang et éligibilité, puis prévention des épidémies) avec environ 10 questions chacun, et ajouter les deux autres ensuite. Écrire et faire relire 40 à 60 questions en un mois est le vrai goulot d'étranglement, plus que le code.

### Alertes épidémiques par zone
1. Un collecteur Go interroge régulièrement des sources officielles (OMS Afrique, Africa CDC, ministère de la Santé), à condition que leurs conditions d'utilisation le permettent.
2. Il extrait maladie, zone, date, niveau, conseils et image.
3. L'alerte entre dans une **file de validation** : le personnel de santé l'approuve ou la rejette.
4. Une fois validée, le serveur envoie une notification aux utilisateurs de la zone concernée.

### Coursier
- Réception des missions de livraison
- Partage de sa position en temps réel
- Mise à jour du statut de livraison

## 6. Fonctionnement de l'alerte en rayon croissant

1. L'hôpital crée une demande urgente (par exemple O- en urgence).
2. Le serveur cherche les donneurs **compatibles, disponibles et éligibles** dans le premier rayon.
3. Les donneurs reçoivent une **notification push**. Sans réponse après un délai, un **SMS de secours** part.
4. Si personne ne répond, le rayon est agrandi et le cycle recommence.
5. Dès qu'un donneur accepte, l'hôpital est informé et les autres alertes sont annulées.

**Paliers à fixer par l'équipe** (exemple : 5 km, puis 10 km, puis 20 km, toutes les 10 minutes). Le **délai minimum entre deux dons** doit être validé avec un professionnel de santé avant le lancement.

### Don à tout moment

1. Le donneur choisit un centre (auquel il est abonné) et un créneau.
2. Si la date est avant son éligibilité, l'application affiche un **avertissement**.
3. Le jour du don, l'hôpital examine le donneur et **décide** s'il est apte.
4. Si oui, les tests sont saisis par le personnel, et le dépistage gratuit est accordé si le centre le propose.

## 7. Architecture

```mermaid
flowchart LR
    A[Application Flutter<br/>rôle donneur] -- TCP + TLS --> S
    B[Application Flutter<br/>rôle hôpital] -- TCP + TLS --> S
    C[Application Flutter<br/>rôle coursier] -- TCP + TLS --> S
    S[Serveur Go<br/>protocole TCP] --> D[(Base PostgreSQL)]
    S --> P[Notifications push]
    S --> M[Passerelle SMS<br/>code de connexion et secours]
    S --> Q[Collecteur Go<br/>sources officielles]
    Q --> V[File de validation<br/>personnel de santé]
    V --> S
    S --> I[Images en HTTPS]
    C -. position GPS .-> S
    A -. tuiles de carte .-> O[OpenStreetMap]
```

**Échanges en temps réel :** mise à jour du stock, nouvelle demande, réponses des donneurs, position du coursier.
**Échanges classiques :** connexion, profil, rendez-vous, résultats.

### Protocole TCP (à spécifier en semaine 1)
- Chaque message : **longueur + JSON** avec un type (`login`, `stock_update`, `blood_request`, `alert`, `courier_position`, etc.), un identifiant de requête et des données.
- **Authentification** au début de la connexion (jeton obtenu après le code SMS).
- **Battements de cœur** réguliers et **reconnexion automatique** du client.
- **Version du protocole** dans chaque message, pour faire évoluer l'application sans la casser.
- **TLS** obligatoire : ce sont des données de santé.

## 8. Données

### Tables principales (à affiner)
- `users` : compte, téléphone, rôle, statut de validation
- `donor_profiles` : groupe sanguin, rhésus, dernier don, disponibilité, position
- `hospitals` et `hospital_staff`
- `blood_stock` : hôpital, groupe, quantité, date de péremption
- `test_results` : résultats des tests faits par l'hôpital pour chaque don
- `donations` et `appointments`
- `blood_requests` : demande, groupe, quantité, urgence, état
- `alerts` : demande, donneur, palier de rayon, canal, réponse
- `deliveries` et `courier_positions`
- `hospital_subscriptions` : donneur, centre, date d'abonnement (un donneur peut avoir plusieurs centres)
- `qr_codes` : identifiant du centre, validité, possibilité de renouvellement
- `campaigns` : centre, thème, catégories ciblées, dates, conditions de gratuité
- `quiz_themes`, `quiz_questions`, `quiz_answers`
- `trainings`, `lessons`, `attestations`
- `hospital_profiles`, `specialties`, `hospital_programs`, `job_postings`, `professional_trainings`
- `children`, `guardians`, `guardian_consents`, `vaccinations`, `vaccination_schedules`, `reminders`
- `epidemic_alerts` (maladie, zone, niveau, image, source, état de validation), `alert_sources`, `zones`

### Confidentialité
- Les résultats de tests sont visibles **uniquement par le donneur concerné** et le personnel de l'hôpital autorisé. Ni les autres donneurs, ni les coursiers, ni les patients n'y ont accès.
- Les notifications **ne contiennent jamais un résultat** : seulement « nouvelle information disponible ».
- Consentement explicite à l'inscription.
- **Données d'enfants** : consentement du parent ou tuteur, accès réservé au parent et au centre de santé concerné, pas de partage avec d'autres utilisateurs.
- Données de santé chiffrées côté serveur, accès journalisé.
- Avant un lancement réel : vérifier la loi camerounaise sur la protection des données personnelles et obtenir l'accord de l'hôpital.

## 9. Planning

Le travail suit le temps libre de chacun, avec **trois repères fixes** :

| Repère | Contenu |
|---|---|
| **Fin de la semaine 1** | Contrat des échanges (liste des appels entre applications et serveur), base de données et maquettes validés |
| **Fin de la semaine 2** | Cœur fonctionnel : stock, demande urgente, alerte en rayon croissant. Point d'étape pour décider ce qu'on coupe |
| **Semaine 4** | Intégration, tests sur de vrais téléphones, répétition de la démonstration |

L'équipe maîtrise Go : les premiers jours servent à mettre en place le serveur commun et le contrat des échanges.

## 10. Répartition proposée (3 personnes)

| Personne | Responsabilités |
|---|---|
| **1. Serveur et données** | API, base de données, connexion par code SMS, temps réel, alerte en rayon croissant, SMS de secours, contrat des échanges |
| **2. Application donneur et hôpital** | Écrans donneur (profil, résultats masquables, alertes, rendez-vous) et hôpital (saisie des tests, stock, demande urgente) |
| **3. Livraison, carte et démo** | Rôle coursier, GPS, OpenStreetMap, suivi de livraison, validation des comptes, maquettes, tests, préparation de la démonstration |

À surveiller : la personne 2 porte deux rôles et la personne 3 la fonction la plus lourde. Les mini-formations et les alertes épidémiques restent à répartir : le collecteur d'alertes irait naturellement à la personne 1, les formations et quiz à la personne 2.

## 11. Hors périmètre de la version scolaire

À étudier après la version scolaire et les premiers retours :
- Jeux, badges, classements et chat de groupe
- Programme de récompenses (crédit téléphone, partenaires)
- Site web pour les hôpitaux
- Plusieurs hôpitaux, puis plusieurs villes
- Paiement par Mobile Money
- Prédiction des pénuries, tableau de bord pour le ministère de la Santé
- Module santé mère-enfant complet : suivi de grossesse, rattrapage des enfants « zéro dose » avec les agents communautaires

## 12. Risques

| Risque | Réponse |
|---|---|
| Quatre rôles et cinq fonctions en moins d'un mois | Protéger le cœur (stock, demande, alerte), reporter le reste |
| Les hôpitaux n'adhèrent pas | Chercher un contact tôt, monter une démonstration convaincante |
| GPS instable pendant la démo | Position simulée de secours |
| Choc à la lecture d'un résultat de dépistage | Écran d'avertissement et contact de soutien |
| Fuite de données médicales | Accès strict, chiffrement, consentement |
| Coût des SMS | Passerelle limitée pour la démo, codes de test |
| Existence de concurrents camerounais | Vérifier avant un lancement réel : des applications lancées en 2018 ont été signalées, leur état actuel n'est pas connu |
| Intégration tardive | Contrat des échanges rédigé dès la semaine 1 |
| Trop de fonctionnalités pour 3 personnes en moins d'un mois | Fixer le périmètre au repère de la semaine 2 et réduire les quiz et le GPS en premier si besoin |
| Code QR copié ou détourné | Le code ne contient que l'identifiant du centre, sans donnée personnelle, et peut être renouvelé |
| Contenu médical erroné dans les quiz | Relecture par un professionnel de santé avant diffusion, drapeau de signalement, peu de questions mais justes |
| Trop de questions à écrire (quatre thèmes) | Commencer par deux thèmes de 10 questions, ajouter les autres selon le temps |
| Récompense perçue comme un paiement du sang | Seulement des services de santé offerts par l'hôpital, jamais d'argent |
| Alerte épidémique fausse ou mal rattachée à une zone | File de validation, source citée, jamais d'envoi sans approbation |
| Droits d'auteur sur le contenu et les images des formations et alertes | Utiliser des contenus libres ou autorisés, citer les sources |
| Fausses offres de recrutement ou informations non vérifiées dans l'espace hôpital | Seuls les hôpitaux validés publient, avec journal des modifications |
| Trop de modules pour 3 personnes (espace hôpital, formations, alertes, quiz, livraison) | Point d'étape à la semaine 2 : garder le cœur (stock, alerte, don, QR) et reporter le reste |
| Fuite ou mauvaise gestion de données d'enfants | Consentement parental, accès restreint, chiffrement, journal d'accès, données simulées pendant la version scolaire |
| Données de vaccination non officielles ou erronées | Saisie réservée aux centres validés, partenariat avec le programme national |
| Connexion TCP coupée en arrière-plan par le téléphone | Notifications push, SMS de secours et reconnexion automatique |
| Protocole maison : erreurs de découpage des messages, authentification, reconnexion | Spécification écrite dès la semaine 1, bibliothèque de messages partagée, tests dédiés |

## 13. Prochaines étapes

1. Vérifier la disponibilité du nom Hémora (Play Store, réseaux sociaux, OAPI)
2. Confirmer la section 4 (recommandations)
3. Rédiger le contrat des échanges et le schéma de base de données
4. Réaliser les maquettes des écrans principaux
5. Compléter la liste des éléments de l'espace hôpital (la ligne « programme… » est coupée dans les notes)
6. Chercher un contact hospitalier ou associatif (par exemple Club 25 Cameroun) pour la suite
7. Écrire la spécification du protocole TCP (format des messages, types, authentification, reconnexion, version)
8. Vérifier quelles sources officielles proposent un flux RSS ou une API, et leurs conditions d'utilisation
9. Étudier un partenariat avec le programme national de vaccination et un centre de santé
10. Décider si le nom Hémora (qui évoque le sang) reste adapté avec le module santé mère-enfant

## 14. Sources

- Journal du Cameroun : besoins annuels en sang, collectes à Yaoundé (fr.journalducameroun.com)
- Cameroon Tribune : pénurie et sensibilisation au don de sang (cameroon-tribune.cm)
- Le360 Afrique : coût des donneurs à Yaoundé (afrique.le360.ma)
- Camer.be : situation de l'Hôpital régional de Bafoussam, mars 2026
- Revue de médecine : banque de sang du CHU de Yaoundé (amub-ulb.be)
- Google, étude de cas LifeBank (about.google)
- Université du Witwatersrand : fidélisation des donneurs (wits.ac.za)
- CitiFM Online : application MoJa au Ghana
- Camer.be / Le Jour : prix de la poche de sang dans l'Adamaoua (2016)
- Cameroon Tribune : demande couverte à 42,5 % (juin 2026)
- Dossier de presse Boissons du Cameroun : campagne de santé de Meiganga (2026)
- HealthLearn : cours court de préparation à Ebola (healthlearn.org)
- Journal du Cameroun : première équipe médicale d'urgence nationale, formation à Ebolowa (août 2026)
- UNICEF Cameroun : couverture vaccinale (unicef.org/cameroon)
- Gavi : enfants « zéro dose » au Cameroun (gavi.org)
- Ministère de la Santé publique : bulletin santé maternelle et infantile, T1 2025 (minsante.cm)
