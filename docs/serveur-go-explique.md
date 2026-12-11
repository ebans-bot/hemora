# Le serveur Go d'Hémora, fichier par fichier

Document de révision pour la présentation. Il explique **ce que fait chaque fichier** du
dossier `server/`, comment circule un message dans le protocole TCP, et les réponses à
donner aux questions les plus probables.

Complément utile : `docs/protocole.md` (le contrat des échanges, message par message).

---

## 0. En une phrase

Le serveur Hémora est un **serveur TCP en Go** : chaque appareil ouvre **une connexion
TLS persistante** sur le port `8000`, échange des **messages JSON précédés de leur
longueur sur 4 octets**, et le serveur peut **pousser des événements** (alerte de sang,
changement de statut) sur cette même connexion, sans que le téléphone ait à redemander.

```
Application Flutter ──TLS 8000──► Server (une goroutine par connexion)
                                   │
              dispatch(env) ───────┤
                                   ├─► auth  : codes SMS, jetons, hachage
                                   ├─► store : données (mémoire + MySQL)
                                   ├─► hub   : envoyer un événement à un appareil
                                   └─► engine: moteur d'alerte à rayon croissant
```

Chiffres à retenir : **34 fichiers `.go`**, environ **9 000 lignes**, **1 seul port**
(`8000`), **une seule dépendance externe** (`go-sql-driver/mysql`).

---

## 1. Le protocole TCP en 30 secondes

Une **trame** = 4 octets de longueur (uint32, big-endian) + le JSON en UTF-8.
Taille maximale d'un message : **1 Mio** (`MaxFrameSize = 1 << 20`).

```
+--------+--------+--------+--------+---------------------------+
|          longueur (uint32)         |        JSON (UTF-8)       |
+--------+--------+--------+--------+---------------------------+
```

Pourquoi ce préfixe ? Sur TCP, un `Read` peut rendre **un morceau** de message, ou
plusieurs messages collés. Sans longueur, impossible de savoir où finit un JSON. Avec,
on lit 4 octets, puis exactement N octets (`io.ReadFull`) : le découpage est fiable.

**L'enveloppe** (`protocol.Envelope`) a toujours la même forme :

```json
{ "v": 1, "id": "cli-42", "type": "request_create",
  "data": { "blood_group": "O", "rh": "-", "units": 2, "urgency": "critical" } }
```

| Champ | Sens | Qui l'envoie |
|---|---|---|
| `v` | version du protocole (1) | toujours |
| `id` | identifiant généré par le client | requête, recopié dans la réponse |
| `type` | nom de l'action (`request_create`…) | requête |
| `ok` / `error` | succès, ou `{code, message}` | réponse |
| `event` | nom de l'événement poussé (`alert_offer`…) | serveur seul |
| `data` | la charge utile | selon le cas |

Donc quatre familles de messages :
1. **requête** client → serveur (`id` + `type` + `data`) ;
2. **réponse** serveur → client (même `id`, `ok:true` + `data`) ;
3. **erreur** (même `id`, `ok:false` + `error.code`) ;
4. **événement** serveur → client (`event`, pas d'`id`) : alerte, annulation, statut.

Les codes d'erreur sont fixés une fois pour toutes (`protocol.go`) : `bad_request`,
`unauthorized`, `forbidden`, `not_found`, `conflict`, `internal`, `unsupported`, plus
`pending_validation` pour un compte hôpital non encore validé.

**Exemple réel** (testé sur le serveur en marche) :

```
→ {"v":1,"id":"multi-1","type":"ping"}
← {"v":1,"id":"multi-1","ok":true,"data":{"online":0,"time":"...","version":1}}
```

---

## 2. Le parcours d'une requête, étape par étape

C'est **la** chaîne à savoir réciter à l'oral :

1. **`main`** (`cmd/hemora-server/main.go`) charge la config, ouvre la base, construit
   `hub`, `engine`, `server`, prépare TLS, puis appelle `srv.ListenAndServe(ctx, tlsConfig)`.
2. **`ListenAndServe`** (`internal/server/server.go`) fait `net.Listen("tcp", ":8000")`,
   enveloppe l'écouteur dans `tls.NewListener` et délègue à `Serve`.
3. **`Serve`** boucle sur `ln.Accept()` et lance **`go s.handleConn(ctx, raw)`** : une
   goroutine par appareil, donc plusieurs clients en parallèle.
4. **`handleConn`** enregistre la connexion dans `s.conns` (carte protégée par un
   `sync.Mutex`), pose un délai de lecture (`IdleTimeout`, 90 s), puis boucle :
   `protocol.ReadFrame(raw)` → `c.handle(env)` → `c.write(resp)`.
5. **`handle`** répond d'abord aux cas spéciaux (`ping`, vérification de version), puis
   impose l'authentification : avant le login, seuls `auth_request_code`,
   `auth_verify_code`, `auth_token` et `auth_logout` passent. Ensuite, il délègue à
   `dispatch`.
6. **`dispatch`** (`dispatch.go`) est un grand `switch env.Type` : c'est la **table de
   routage** du protocole (≈ 50 types de messages). Un type inconnu renvoie
   `unsupported`.
7. **Le handler** (`handlers_*.go`) décode `data` dans un DTO de `internal/api`, vérifie
   les droits (`requireStaff`, `requireRole`, `staffHospital`), appelle une méthode du
   **store**, et renvoie `protocol.NewResponse(id, résultat)` ou une erreur.
8. **`store`** applique la règle métier sur les données en mémoire, puis persiste
   (MySQL ou JSON) avant de rendre la main.
9. **La réponse** repart par `c.write` (sous `writeMu`, pour ne jamais mélanger deux
   écritures concurrentes sur le même flux).

**Et les événements poussés ?** Après un login réussi, `c.bind` crée un `hub.Client`,
l'enregistre dans le hub et démarre **`go c.writePump()`** : une goroutine qui attend sur
le canal de sortie du client (`c.hc.Out()`) et écrit tout ce qu'on lui dépose. Quand le
moteur d'alerte veut prévenir un donneur, il fait `hub.SendUser(userID, protocol.NewEvent(...))` :
le message sort tout seul sur la bonne connexion, sans requête du téléphone.

C'est **le point fort à souligner** : un seul canal, deux sens — requête/réponse *et*
notifications temps réel — sans WebSocket ni polling.

---

## 3. Fichier par fichier

### `server/go.mod` / `go.sum`
Déclarent le module `hemora/server`, la version de Go (`1.24`) et l'unique dépendance
externe : le pilote MySQL. Tout le reste est bibliothèque standard (`net`, `crypto/tls`,
`encoding/json`, `log/slog`…).

### `server/hemora-server.exe`
Binaire compilé (`go build ./...`), pas du code : c'est l'exécutable de démonstration.

### `server/certs/cert.pem` et `server/certs/key.pem`
Certificat **auto-signé** `CN=hemora.local` et sa clé privée, générés par
`internal/tlscert`. En production, on les remplace par un certificat d'autorité reconnue :
**une clé privée de démo ne doit jamais partir en production**.

### `cmd/hemora-server/main.go` — le point d'entrée (163 lignes)
`func main()` assemble les briques et ne contient aucune règle métier :
- `config.Load()` : lit les variables `HEMORA_*` ;
- `store.Open(...)` (JSON) ou `store.OpenMySQL(...)` : choisit la base selon `HEMORA_DB` ;
- `notify.NewDevChannel()` : canal SMS/push simulé (log console) ;
- `hub.New()` : registre des connexions ;
- `engine.New(...)` + `eng.Start(ctx)` : démarre le moteur d'alerte en tâche de fond ;
- `tlscert.LoadOrCreate(cfg.CertDir)` : charge ou crée le certificat, affiche son
  empreinte SHA-256 (le client peut ainsi vérifier qu'il parle au bon serveur) ;
- `server.New(...)` puis `ListenAndServe(ctx, tlsConfig)` ;
- `signal.NotifyContext` : **Ctrl+C = arrêt propre** (fermeture de l'écouteur, de toutes
  les connexions, de la base).
- `logServerAddresses` / `lanAddresses` : affichent au démarrage les IP du PC
  (« accessible aux appareils du même réseau hote=… port=8000 ») et préviennent si
  l'écoute est limitée à `127.0.0.1`.

À dire : « main ne fait que du câblage ; toute la logique est dans internal ».

### `internal/config/config.go` — la configuration (119 lignes)
Un struct `Config` et `Load()` qui lit l'environnement avec des valeurs par défaut sûres :
`HEMORA_ADDR=:8000` (toutes les interfaces), `HEMORA_TLS=true`, `HEMORA_DB=mysql`,
`HEMORA_DSN`, `HEMORA_DEV=true`, `HEMORA_SEED`, `HEMORA_TIERS=5,10,20`,
`HEMORA_TIER_WAIT`, `HEMORA_SMS_AFTER`, `HEMORA_LOG`.
Petites fonctions `env`, `envBool`, `envDuration`, `envFloats` : une variable absente ou
mal écrite ne plante pas le serveur, elle retombe sur la valeur par défaut.
En mode démo (`HEMORA_DEV=true`), les délais sont courts (60 s par palier, SMS après 25 s)
pour que la démonstration tienne dans le temps d'un oral.

### `internal/protocol/` — le format des messages
- **`protocol.go`** : `Version = 1`, `MaxFrameSize = 1 << 20`, le struct `Envelope`,
  `Error`, les codes d'erreur, et les constructeurs `NewRequest`, `NewResponse`,
  `NewError`, `NewEvent`, plus `Decode` (désérialise `data` dans le DTO demandé).
- **`framing.go`** : `ReadFrame(io.Reader)` et `WriteFrame(io.Writer, *Envelope)`.
  Lecture : 4 octets → `binary.BigEndian.Uint32` → refus si > 1 Mio (`ErrFrameTooLarge`)
  → `io.ReadFull` → `json.Unmarshal`. Écriture : `json.Marshal`, calcul de la longueur,
  un seul `Write` du tout.
- **`protocol_test.go`** : vérifie l'aller-retour d'une trame et le refus d'une trame trop
  grosse. C'est le test à citer pour prouver que le format est verrouillé.

### `internal/server/` — le serveur et ses handlers
- **`server.go`** : le cœur réseau. `Config{Addr, DevMode, IdleTimeout}`,
  `Server{db, hub, otp, channel, engine, conns map[*conn]struct{}, mu, closing}`.
  `ListenAndServe`, `Serve` (Accept + goroutine), `Close` (arrêt propre), le type `conn`
  (une connexion : `raw net.Conn`, `peer`, `writeMu`, `closed`, `authed`, `user`,
  `token`, `hc *hub.Client`), `handleConn`, `handle`, `bind`, `writePump`, `write`,
  `close`. Puis les utilitaires partagés par les handlers : `decode[T]` (générique,
  décode et transforme une erreur JSON en réponse `bad_request`), `forbid`, `bad`,
  `internal`, `requireRole`, `requireStaff`, `staffHospital`, `storeError` (traduit
  `store.ErrNotFound`/`ErrConflict`/`ErrInvalidState` en `not_found`/`conflict`).
  - Détail de concurrence : chaque connexion a son `writeMu`, le hub a son
    `sync.RWMutex`, le serveur son `sync.Mutex` sur `conns` ; aucun accès concurrent non
    protégé à une map — sinon Go panique.
- **`dispatch.go`** : le `switch` de routage d'environ 50 types, groupé par domaine
  (profil, hôpitaux/stock, demandes/alertes, rendez-vous/résultats, abonnements/QR,
  contenus, propositions, notifications, mère-enfant, réglages donneur, outils staff,
  helpers de dev). Sert de **sommaire du protocole** à montrer au jury.
- **`handlers_auth.go`** : toute la connexion.
  - `handleRequestCode` : normalise le numéro, vérifie le format et le rôle, réserve un
    code à 6 chiffres (`otp.Issue`), l'envoie par le canal SMS, et **en mode démo le
    renvoie dans `dev_code`** — c'est ce qui permet de se connecter sans passerelle SMS.
  - `handleVerifyCode` : si le numéro est inconnu, **crée le compte** (client actif,
    hôpital `pending`), crée le profil donneur (groupe, ville, position), gère le
    **bootstrap** du tout premier compte hôpital (sinon personne ne pourrait valider le
    premier hôpital), vérifie le code, refuse un compte en attente
    (`pending_validation`), puis crée une **session** et renvoie le jeton + le profil.
  - `handleTokenAuth` : reconnexion silencieuse avec le jeton déjà stocké sur l'appareil.
  - `authResult` : construit la réponse commune (utilisateur, jeton, hôpital du staff).
  - `validRole` : seuls `client` et `hospital` existent — modèle v2 à deux acteurs.
- **`handlers_common.go`** : tout ce qui est partagé entre les deux rôles — profil
  (`profile_get`, `profile_update`, `auth_logout`), hôpitaux (`hospital_list`,
  `hospital_get`, `hospital_update`), stock (`stock_list`), contenus (`campaign_*`,
  `quiz_*`, `training_*`, `attestation_list`), épidémies (`epidemic_list`,
  `epidemic_validate`), notifications (`notification_list`, `notification_read`),
  validation de compte (`account_validate`, réservée au staff), et le helper de démo
  `dev_outbox` (relit les SMS simulés).
- **`handlers_donor.go`** : le côté client/donneur — disponibilité
  (`donor_set_availability`), position (`donor_set_location`), alertes reçues
  (`alert_list`, `alert_response`), rendez-vous (`appointment_create`, `appointment_list`,
  `appointment_status`), analyses protégées par mot de passe (`analyses_lock`,
  `analyses_unlock`, `results_get`), abonnement par QR (`subscription_qr`,
  `subscription_list`, `subscription_remove`), côté staff sur les abonnés
  (`staff_subscribers`, `staff_qr_get`, `staff_qr_rotate`), mère-enfant (`child_create`,
  `child_list`, `vaccination_list`, `reminder_list`, `reminder_done`).
- **`handlers_hospital.go`** : le côté hôpital — `stock_update` (met à jour des poches et
  diffuse l'événement de stock),   `request_create` (valide groupe/quantité/urgence, exige un compte
  hospitalier rattaché à son centre, crée la demande puis appelle
  `engine.Announce` qui déclenche l'alerte), `request_list`, `request_get`, `request_close`,
  `donation_record` (enregistre un don, met à jour stock, éligibilité, total),
  `result_submit` (résultats d'analyses, chiffrés côté donneur), `vaccination_add`.
- **`handlers_proposals.go`** : l'initiative du client (modèle v2, D2) —
  `proposal_create` (proposer un don ou une collecte à un hôpital précis),
  `proposal_list`, `proposal_decide` (l'hôpital accepte/refuse, ce qui peut créer un
  rendez-vous ou une campagne), `proposal_cancel`, et `notifyUser` (notification en base
  + événement temps réel).
- **`server_test.go`** : les tests d'intégration. Un vrai serveur en mémoire est démarré
  (`startServer`), un client de test parle le protocole (`dial`, `call`, `mustCall`,
  `waitEvent`, `login`), et les scénarios couvrent : mauvais code refusé, parcours complet
  demande → alerte → acceptation → don, quiz/formation, client interdit de créer une
  demande de sang, validation du deuxième compte hôpital, bootstrap du premier hôpital,
  type de message inconnu, publication de contenus. **C'est la meilleure preuve à
  montrer** que le protocole fonctionne de bout en bout.

### `internal/api/dto.go` — les charges utiles (496 lignes)
Uniquement des structs JSON : `AuthRequestCode`, `AuthResult`, `RequestCreate`,
`StockUpdate`, `ProposalCreate`… Convention `verbe_nom`. Aucune logique : ce fichier sert
de **dictionnaire du protocole** côté serveur, en vis-à-vis de `docs/protocole.md`.
Les types commençant par `Event...` sont les événements poussés par le serveur.

### `internal/auth/auth.go` — codes, jetons, mots de passe
- `OTPStore` : codes SMS en mémoire, `Issue` (6 chiffres aléatoires, TTL **5 minutes**,
  limitation du nombre de tentatives), `Verify` (consomme le code), `Peek` (lecture pour
  la démo).
- `NewToken` : jeton de session aléatoire (128 bits, URL-safe).
- `NewID(prefix)` : identifiants lisibles (`usr_`, `hos_`, `alt_`, `cx_`).
- `HashPassword` / `CheckPassword` : **PBKDF2** avec sel aléatoire, stocké `sel:empreinte`
  — le mot de passe des analyses n'est jamais stocké en clair.
- `normalisePhone` : format camerounais canonique (`+237…`), pour que `690…` et
  `+237690…` soient le même compte.
- `Reference` : référence courte pour les documents.

### `internal/hub/hub.go` — le registre des connexions (146 lignes)
`Client` = un appareil connecté (`ID`, `UserID`, `Role`, `Phone`, canal `out` de **64**
messages, canal `closed`, `sync.Once`).
`Send` dépose une enveloppe **sans bloquer** : si la file du téléphone est pleine (client
trop lent), on **ferme sa connexion** plutôt que de ralentir tout le serveur.
`Hub` = `map[userID]map[*Client]struct{}` protégée par `sync.RWMutex` :
- `Register` / `Unregister` : arrivée/départ d'un appareil ;
- `SendUser` : tous les appareils d'un utilisateur (multi-téléphone) ;
- `SendUsers` : une liste d'utilisateurs, sans doublon ;
- `SendRole` : diffusion par rôle (tous les hôpitaux, par exemple) ;
- `Online`, `Count` : présence et nombre d'appareils **authentifiés** (ce que renvoie
  `ping.data.online`).

### `internal/engine/engine.go` — le moteur d'alerte (374 lignes)
C'est la partie « intelligence » du projet, à expliquer en premier si on te demande
l'originalité.
- `Start` lance une goroutine avec un **ticker de 5 s** ; `sweep` examine les demandes en
  statut `searching`, puis les rappels.
- `advance` : si aucune offre n'existe → `dispatch(tier 0)` ; si toutes les offres ont
  répondu ou expiré, ou si `TierWait` est dépassé → palier suivant ; dernier palier →
  `exhaust`.
- `dispatch(requestID, tier)` filtre les donneurs : pas déjà contacté, **disponible**,
  **éligible** (délai après le dernier don), **compatible** (`geo.CanDonateTo`), et situé
  **entre le rayon précédent et le rayon courant** (anneau, pas disque : on n'alerte
  jamais deux fois la même personne). Puis il crée les `AlertOffer`, met à jour le palier,
  envoie une notification en base, pousse l'événement `alert_offer` au donneur et prévient
  le staff de l'hôpital.
- `escalate` : agrandit le rayon, annule les offres encore en attente
  (`alert_cancelled`), relance `dispatch`.
- `exhaust` : statut `exhausted`, le staff est prévenu qu'aucun donneur n'a été trouvé.
- `Respond` : enregistre la réponse du donneur, le rend indisponible s'il accepte,
  prévient l'hôpital, annule les autres offres de la demande.
- `Cancel` : clôture (annulation, pourvu, etc.).
- `remindPendingOffers` : bascule en **SMS** si le push n'a pas été lu après `SMSAfter`.
- `remindAppointments` / `remindVaccinations` : rappels de rendez-vous et de vaccins.
- `notify` / `notifyStaff` : notification persistée + événement temps réel.
- `PublishEpidemic`, `BroadcastStock`, `Announce` : diffusion d'alertes épidémiques, de
  stock, et annonce d'une demande.

À dire : « le moteur est un élargissement progressif de rayon 5 → 10 → 20 km, avec
repli SMS ; il tourne en tâche de fond et utilise le hub pour pousser en temps réel ».

### `internal/geo/geo.go` — distances et compatibilité
`DistanceKm` : formule de **haversine** (distance orthodromique en km).
`Group`, `SplitGroup` : normalise « O- » en groupe + rhésus.
`CanDonateTo` : **table de compatibilité** des groupes sanguins (qui peut donner à qui).
`CompatibleDonorGroups` : l'inverse, pour proposer les groupes receveurs.
`geo_test.go` vérifie la compatibilité et une distance connue.

### `internal/model/model.go` — le domaine (399 lignes)
Tous les objets métier en structs avec tags JSON : `User`, `DonorProfile`, `Hospital`,
`HospitalStaff`, `StockItem` (`LowLevel` = ≤ 3 poches), `BloodRequest`
(`searching | donor_found | fulfilled | cancelled | exhausted`), `AlertOffer`
(`sent | accepted | declined | expired | cancelled`), `Appointment`, `Donation`,
`TestResult`, `Proposal`, `Campaign`, `Quiz*`, `Training`, `Attestation`,
`EpidemicAlert`, `Child`, `Vaccination`, `Reminder`, `Notification`, `Subscription`,
`Session`, `Coord`. Constantes de rôles (`client`, `hospital`) et de statuts.
Le même struct sert **en mémoire, en base et sur le fil** : un seul format, aucune
traduction à maintenir.

### `internal/notify/notify.go` — SMS et push
`Channel` est une **interface** (`SendSMS`, `SendPush`) : contrat abstrait.
`DevChannel` l'implémente en écrivant dans les logs et dans une boîte de sortie bornée
(`Outbox`), ce qui permet la démo sans compte opérateur. En production, on écrit une
autre implémentation (Twilio, Orange SMS, FCM) **sans toucher au reste du code** : c'est
l'exemple d'interface à citer.

### `internal/store/` — la persistance
- **`store.go`** : le type `DB` (données en mémoire + `sync.RWMutex` + fichier JSON
  optionnel) et `Data`, la structure complète (users, profils, hôpitaux, stock, demandes,
  offres, rendez-vous, contenus, notifications…). `Open` charge le JSON ou en crée un,
  `NewMemory` pour les tests, `saveLocked` écrit le fichier de façon **atomique**
  (fichier temporaire + renommage) après chaque mutation, `normalise` répare/complète les
  données anciennes. Puis les opérations de base : `UserByPhone`, `CreateUser`,
  `UpdateUser`, `CreateSession`, `SessionUser`, `DeleteSession`, `Stats`.
  Le verrou unique garantit qu'une lecture ne voit jamais un état à moitié modifié.
- **`mysql.go`** : la persistance MySQL. Choix assumé et à savoir défendre : **le domaine
  reste en mémoire** (c'est lui qui porte les règles : éligibilité, compatibilité,
  confidentialité des analyses) et **MySQL est la source de vérité au repos**. La base est
  chargée au démarrage, puis **réécrite intégralement dans une transaction** après chaque
  mutation (`saveMySQLLocked` → `writeAll`). Pour quelques centaines de lignes, c'est
  simple et cela garantit qu'aucune table ne diverge des autres. Les indicateurs du
  tableau de bord hôpital viennent, eux, de **vues SQL** (`hospital_kpis`,
  `donor_retention`) : la base ne sert pas que de miroir. `orNull`, `nullTimePtr`,
  `strOf`, `stringList` aident à convertir les valeurs NULL.
- **`mysql_load.go`** : `load()` + un `loadXxx()` par table (users, sessions, hôpitaux,
  donneurs, staff, QR, stock, abonnements, propositions, demandes, offres, rendez-vous,
  dons, résultats, campagnes, quiz, formations, attestations, épidémies, enfants,
  vaccinations, rappels, notifications), puis `fillDerived()` recalcule les champs
  déduits (éligibilité, niveaux bas). Appelé **une seule fois**, avant d'accepter des
  connexions.
- **`donors.go`** : profils donneurs (création/mise à jour, disponibilité, position,
  liste, donneurs d'un hôpital), mot de passe des analyses
  (`SetAnalysesPassword`/`CheckAnalysesPassword`), dons et résultats d'analyses.
- **`hospitals.go`** : hôpitaux (CRUD léger, centres validés), staff
  (`AddStaff`, `ActivateStaff`, `StaffOfHospital`, `StaffCount`), **bootstrap** du
  premier hôpital, **stock** (`Stock`, `SetStock`, `AdjustStock`, `StockOf`),
  **QR** (`EnsureQR`, `RotateQR`, `HospitalByQR`), **abonnements**
  (`Subscribe`, `SubscriptionsOf`, `Unsubscribe`).
- **`requests.go`** : demandes de sang et offres d'alerte. `CreateRequest`,
  `ListRequests`, `CloseRequest`, `CreateOffers`, `OffersByRequest`,
  `OffersOfDonor`, `RespondOffer` (accepte/refuse, annule les autres offres, passe la
  demande à `donor_found`), `EscalateRequest` (nouveau palier, expire les offres
  précédentes), `PendingOffers`, `MarkOfferReminded` ; plus les rendez-vous
  (`CreateAppointment`, `ListAppointments`, `SetAppointmentStatus`, `DueReminders`).
  `ErrInvalidState` y est défini : une transition interdite est refusée.
- **`proposals.go`** : propositions du client (`CreateProposal`, `Proposal`,
  `ProposalsOfClient`, `ProposalsOfHospital`, `DecideProposal`, `AttachProposal`,
  `CancelProposal`, `enrichProposalLocked` qui ajoute les noms d'hôpital/client).
- **`content.go`** : campagnes, quiz (thèmes, questions, correction, tentatives),
  formations et attestations, alertes épidémiques (validation par le staff, utilisateurs
  d'une zone), notifications (création, liste, marquage lu), mère-enfant (enfants,
  vaccinations, rappels).
- **`seed.go`** : `SeedMode` (`none`, `base`, `demo`), `ParseSeedMode`, `seed`,
  `seedHospitals`, `seedDemo`. **`none`** = base vide, **`base`** = centres de référence
  sans données simulées, **`demo`** = jeu de démonstration. C'est le réglage qui évite de
  laisser des données de test en base.
- **`seed_content.go`** : le contenu de démonstration (thèmes de quiz, questions,
  formations, campagnes) et deux petits helpers (`addTheme`, `addQuestions`).
- **`seed_test.go`** : vérifie que `demo` contient bien le jeu de démo, que `base` ne
  contient **aucune donnée simulée**, que `none` donne une base vide, et qu'ouvrir une
  base existante ne la réinitialise pas.
- **`helpers.go`** : `randomToken` (128 bits), `StockKey`, `QRValue`, `nowUTC`
  (tout l'horodatage est en UTC).

### `internal/tlscert/tlscert.go` — le certificat
`LoadOrCreate(dir)` : si `cert.pem`/`key.pem` existent, les charge ; sinon génère un
certificat auto-signé **ECDSA P-256** (10 ans), dont le `CN` est `hemora.local`, valable
pour `localhost`, `hemora.local`, `127.0.0.1`, `::1` et **toutes les IP locales** de la
machine ; il l'écrit en PEM (clé en `0600`) et retourne l'empreinte SHA-256 affichée au
démarrage. `localIPs`, `fingerprint`, `fileExists`
complètent le fichier. C'est ce qui permet un TLS fonctionnel sans autorité de
certification, en sachant que l'app accepte explicitement ce certificat local.

---

## 4. Les quatre choses à savoir expliquer (les questions qui tombent)

**« Pourquoi TCP et pas HTTP/REST ? »**
Parce que le besoin est **bidirectionnel et temps réel** : une alerte de sang doit arriver
sur le téléphone sans que celui-ci interroge le serveur toutes les secondes. Une
connexion persistante + des événements poussés donnent ça nativement, avec un protocole
minuscule (une trame = 4 octets + JSON) et une seule bibliothèque standard.

**« Comment plusieurs téléphones peuvent-ils être connectés ? »**
`Serve` fait `go handleConn` par connexion : chaque appareil a sa goroutine, son `conn`,
sa file d'envoi dans le hub. Le hub indexe par utilisateur, donc un compte peut avoir
plusieurs appareils, et `SendUser` les arrose tous. Testé : 5 connexions TLS simultanées,
5 réponses.

**« Et si un téléphone est lent ou se déconnecte ? »**
File bornée de 64 messages : au-delà, on ferme cette connexion (`Slow consumer`) au lieu
de bloquer le serveur. Détection de déconnexion par erreur de lecture ou délai
d'inactivité de 90 s ; `defer c.close()` nettoie le hub et la carte `conns`.

**« Où sont les données ? »**
En mémoire pour les règles métier, dans MySQL pour le repos (rechargé au démarrage,
réécrit en transaction après chaque mutation), avec un mode JSON sans dépendance pour la
démo hors ligne. La base n'est pas un simple miroir : les KPI du tableau de bord viennent
de vues SQL.

**« Comment l'appareil sait-il à qui il parle ? »**
TLS 1.2 minimum, certificat auto-signé dont l'empreinte SHA-256 est affichée au
démarrage ; l'app affiche et accepte ce certificat local en démo. En production :
certificat d'autorité reconnue.

---

## 5. Commandes utiles pour la démonstration

```bash
cd server

go build ./...                          # compile tout (produit hemora-server.exe)
go run ./cmd/hemora-server              # démarre sur :8000, TLS activé
go test ./...                           # tests protocole, geo, store, intégration serveur
go vet ./...                            # contrôles statiques
gofmt -l .                              # doit ne rien afficher

# démo courte (délais accélérés)
HEMORA_TIER_WAIT=10s HEMORA_SMS_AFTER=5s go run ./cmd/hemora-server

# base vide, sans données de démonstration
HEMORA_SEED=none go run ./cmd/hemora-server
```

Au démarrage, lire dans les logs :
`msg="serveur Hémora à l'écoute" addr="[::]:8000" tls=true` puis
`msg="accessible aux appareils du même réseau" hote=<IP du PC> port=8000` : c'est
l'adresse à saisir dans les Réglages de l'application.

---

## 6. Plan de présentation suggéré (5 minutes)

1. **Le problème** : trouver des donneurs compatibles autour d'un hôpital, vite.
2. **L'architecture** : app Flutter ↔ serveur Go, une connexion TLS persistante, JSON
   tramé de 4 octets.
3. **Le parcours** : `main` → `Serve` → une goroutine par client → `ReadFrame` →
   `handle` (auth) → `dispatch` → handler → store → réponse ; et les événements poussés
   par le hub.
4. **Le moteur d'alerte** : paliers 5/10/20 km, compatibilité, éligibilité, repli SMS.
5. **La persistance** : mémoire pour les règles, MySQL pour le repos, JSON pour la démo.
6. **La preuve** : `go test ./...` (scénario demande → alerte → acceptation → don) et
   deux téléphones connectés en même temps.
