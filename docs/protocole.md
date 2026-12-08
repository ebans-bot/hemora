# Contrat des échanges — protocole Hémora v1

Ce document est le livrable « contrat des échanges » du repère de fin de semaine 1.
Il décrit exactement ce que le serveur Go et l'application Flutter s'envoient.

## 1. Transport

| Élément | Choix |
|---|---|
| Transport | TCP, une connexion persistante par appareil |
| Chiffrement | TLS 1.2 minimum (certificat auto-signé en démo, autorité reconnue en production) |
| Port par défaut | `7070` |
| Encodage | UTF-8 |
| Format | JSON, une enveloppe par message |

Chaque message est précédé de sa longueur en **4 octets big-endian** (uint32),
puis du JSON. La taille maximale d'un message est de 1 Mio (les images ne
passent jamais par TCP : elles sont servies en HTTPS).

```
+--------+--------+--------+--------+---------------------------+
|             longueur (uint32)      |        JSON (UTF-8)       |
+--------+--------+--------+--------+---------------------------+
```

## 2. Enveloppe

```json
{
  "v": 1,
  "id": "cli-42",
  "type": "request_create",
  "data": { "blood_group": "O", "rh": "-", "units": 2, "urgency": "critical" }
}
```

| Champ | Présent dans | Rôle |
|---|---|---|
| `v` | toujours | version du protocole (`1`) |
| `id` | requête et réponse | identifiant généré par le client, recopié dans la réponse |
| `type` | requête | nom du message (voir §5) |
| `ok` | réponse | `true` si succès, `false` si erreur |
| `error` | réponse en erreur | `{ "code": "...", "message": "..." }` |
| `event` | événement serveur | nom de l'événement (voir §6), à la place de `id` |
| `data` | selon le message | charge utile |

Le client doit ignorer les champs inconnus : c'est ce qui permet d'ajouter des
champs sans casser les anciennes versions.

### Codes d'erreur

`bad_request`, `unauthorized`, `forbidden`, `not_found`, `conflict`,
`unsupported`, `internal`, plus `pending_validation` à la connexion d'un compte
non encore validé.

## 3. Connexion et authentification

1. Le client ouvre la connexion TCP + TLS.
2. `auth_request_code` avec le numéro de téléphone (et le rôle pour une première
   inscription). Le serveur envoie un code à 6 chiffres par SMS (`dev_code` est
   renvoyé dans la réponse uniquement quand `HEMORA_DEV=true`).
3. `auth_verify_code` avec le code. Le serveur crée le compte si nécessaire,
   vérifie le statut, ouvre une session et renvoie un jeton.
4. Les connexions suivantes peuvent envoyer directement `auth_token` avec le
   jeton conservé sur l'appareil.

Règles :

- un code expire après **5 minutes** et tolère **5 tentatives** ;
- une session dure **30 jours** ;
- les comptes **hôpital** et **coursier** sont créés avec le statut `pending` :
  ils ne peuvent pas se connecter avant validation par un hôpital
  (`account_validate`) ;
- sans message d'authentification, seul `ping`, `auth_*` et `auth_logout` sont
  acceptés.

### Battements de cœur et reconnexion

Le client envoie `ping` toutes les **25 secondes** ; le serveur ferme une
connexion silencieuse après **90 secondes**. En cas de coupure, le client se
reconnecte avec un délai croissant (1 s, 2 s, 4 s… plafonné à 30 s) puis renvoie
`auth_token`. Les événements manqués sont récupérables par les messages de
lecture (`alert_list`, `notification_list`, `request_list`, …) : le temps réel
n'est jamais la seule source de vérité.

## 4. Rôles

| Rôle | Droits principaux |
|---|---|
| `donor` | profil, analyses, alertes, rendez-vous, abonnements QR, quiz, formations |
| `hospital` | stock, demandes, résultats, campagnes, QR, livraisons, alertes épidémiques, vaccinations |
| `courier` | missions, position GPS, statut de livraison |
| `patient` | demande de sang, suivi, enfants, vaccinations, alertes |

Le rôle `hospital` n'est utile qu'une fois le compte rattaché à un hôpital
(`hospital_staff`). Un compte hôpital non rattaché reçoit `forbidden`.

## 5. Messages client → serveur

`Rôle` indique le rôle minimal ; « tous » signifie tout compte connecté.

### Profil et compte

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `profile_get` | tous | — | `{user, donor?, hospital?, subscriptions, children?, attestations?}` |
| `profile_update` | donneur | `{full_name?, city?, blood_group?, rh?, lat?, lng?, birth_date?, weight_kg?, preferred_center?}` | comme `profile_get` |
| `auth_logout` | tous | — | `{}` |
| `donor_set_availability` | donneur | `{available}` | `{available}` |
| `donor_set_location` | donneur | `{lat, lng, city?}` | `{}` |

### Hôpitaux et stock

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `hospital_list` | tous | `{validated_only?}` | `{hospitals: [...]}` |
| `hospital_get` | tous | `{id}` | `{hospital, staff}` (+ `qr_token` si personnel) |
| `hospital_update` | hôpital | `{description?, address?, phone?, open_hours?, specialties?, programs?, lat?, lng?}` | `{hospital}` |
| `stock_list` | tous | `{hospital_id?}` | `{items: [{hospital, blood_group, rh, units, low_level, updated_at}]}` |
| `stock_update` | hôpital | `{blood_group, rh, units}` | `{item}` + événement `stock_update` |

### Demandes et alertes

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `request_create` | hôpital, patient | `{hospital_id?, blood_group, rh, units, urgency, note?, patient_id?, patient_name?}` | `{request}` |
| `request_list` | hôpital, patient | `{scope}` (`hospital`, `mine`, `open`) | `{requests: [...]}` |
| `request_get` | concernés | `{id}` | `{request, offers?}` |
| `request_close` | hôpital, patient | `{id, status}` (`cancelled`, `fulfilled`) | `{request}` |
| `alert_list` | donneur | `{only_pending?}` | `{alerts: [{offer, request, hospital, distance_km}]}` |
| `alert_response` | donneur | `{offer_id, accept}` | `{offer, request, message}` |

`urgency` vaut `critical`, `urgent` ou `planned`. Une demande créée est
immédiatement prise en charge par le moteur de rayon croissant.

### Rendez-vous, dons et analyses

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `appointment_create` | donneur | `{hospital_id, scheduled_at, note?}` | `{appointment, early_warning, message?}` |
| `appointment_list` | donneur, hôpital | `{scope}` (`mine`, `hospital`) | `{appointments: [...]}` |
| `appointment_status` | donneur, hôpital | `{id, status}` | `{appointment}` |
| `donation_record` | hôpital | `{donor_id, appointment_id?, blood_group?, rh?, donated_at?}` | `{donation}` |
| `result_submit` | hôpital | `{donation_id, donor_id, hiv, hepatitis_b, hepatitis_c, syphilis, malaria, hemoglobin, notes?}` | `{result}` |
| `results_get` | donneur | `{password?}` | `{locked, unlocked, warning?, results}` |
| `analyses_lock` | donneur | `{password}` | `{locked}` |
| `analyses_unlock` | donneur | `{password}` | `{locked, unlocked, warning, results}` |

`early_warning` est vrai si le créneau est avant la date d'éligibilité
conseillée (90 jours après le dernier don) : l'application avertit, l'hôpital
décide le jour du don.

### Abonnements et QR

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `subscription_qr` | donneur, patient | `{token}` | `{subscription, hospital}` |
| `subscription_list` | tous | — | `{subscriptions: [...]}` |
| `subscription_remove` | tous | `{hospital_id}` | `{}` |
| `staff_subscribers` | hôpital | — | `{donors: [...]}` |
| `staff_qr_get` | hôpital | — | `{token, hospital_id}` |
| `staff_qr_rotate` | hôpital | — | `{token, hospital_id}` |

Le code QR ne contient que le jeton du centre (`HEM-…`), jamais de donnée
personnelle, et peut être renouvelé.

### Campagnes, quiz, formations

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `campaign_list` | tous | `{hospital_id?, theme?, audience?}` | `{campaigns: [...]}` |
| `campaign_create` | hôpital | `{title, theme, audience, description, location, starts_at, ends_at, free_screening, image_url?}` | `{campaign}` |
| `quiz_theme_list` | tous | — | `{themes: [...]}` |
| `quiz_get` | tous | `{theme_id}` | `{theme, questions: [{id, prompt, options: [{id, label}]}]}` |
| `quiz_submit` | tous | `{theme_id, answers: [{question_id, option_id}]}` | `{attempt}` (score, correction, explications) |
| `quiz_attempts` | tous | — | `{attempts: [...]}` |
| `training_list` | tous | — | `{trainings: [...]}` |
| `training_get` | tous | `{id}` | `{training, lessons}` |
| `training_complete` | tous | `{id}` | `{attestation}` |
| `attestation_list` | tous | — | `{attestations: [...]}` |

### Alertes épidémiques

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `epidemic_list` | tous | `{status?, zone?}` (le public ne voit que `published`) | `{alerts: [...]}` |
| `epidemic_validate` | hôpital | `{id, publish}` | `{alert}` + diffusion si publication |

### Livraisons

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `delivery_create` | hôpital | `{request_id, courier_id, destination, lat?, lng?}` | `{delivery, request, positions}` |
| `delivery_list` | coursier, hôpital, patient | `{scope}` | `{deliveries, couriers?}` |
| `delivery_get` | concernés | `{id}` | `{delivery, request, positions}` |
| `delivery_status` | coursier, hôpital | `{id, status, lat?, lng?}` | `{delivery}` |
| `courier_position` | coursier | `{delivery_id, lat, lng, speed_kmh?}` | `{position}` |

Statuts : `assigned` → `picked_up` → `in_transit` → `delivered` (ou
`cancelled`).

### Notifications

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `notification_list` | tous | `{unread_only?}` | `{notifications: [...]}` |
| `notification_read` | tous | `{id}` | `{}` |

### Santé mère-enfant

| `type` | Rôle | Données | Réponse |
|---|---|---|---|
| `child_create` | patient | `{full_name, birth_date, sex, consent}` | `{child}` |
| `child_list` | patient | — | `{children: [...]}` |
| `vaccination_list` | patient, hôpital | `{child_id?}` | `{child?, vaccinations, reminders?}` |
| `vaccination_add` | hôpital | `{child_id, vaccine, dose_number, administered_at?, next_due_at?, notes?}` | `{vaccination}` |
| `reminder_list` | tous | — | `{reminders: [...]}` |
| `reminder_done` | tous | `{id}` | `{}` |

### Outils de démonstration

| `type` | Condition | Données | Réponse |
|---|---|---|---|
| `ping` | même non authentifié | — | `{time, version, online}` |
| `dev_outbox` | `HEMORA_DEV=true` | `{limit?}` | `{messages, stats, online}` |
| `account_validate` | hôpital | `{phone, active, hospital_id?, position?}` | `{user}` |

## 6. Événements serveur → client

| `event` | Destinataire | Données |
|---|---|---|
| `alert_offer` | donneur sollicité | `{offer, request, hospital, distance_km}` |
| `alert_cancelled` | donneur | `{request_id, reason}` |
| `request_status` | personnel de l'hôpital | `{request, reason}` |
| `stock_update` | personnel + abonnés du centre | `{item}` |
| `delivery_assigned` | coursier | `{delivery}` |
| `delivery_status` | coursier, hôpital, patient | `{delivery}` |
| `courier_position` | hôpital, patient | `{position}` |
| `notification` | utilisateur concerné | `{notification}` |
| `epidemic_alert` | utilisateurs de la zone | `{alert}` |

Un événement ne remplace pas une réponse : le client garde un identifiant de
requête et attend la réponse correspondante. Les événements peuvent arriver
avant ou après une réponse.

## 7. Moteur d'alerte en rayon croissant

1. Une demande `searching` est créée.
2. Le moteur sélectionne les donneurs **disponibles**, **éligibles**
   (`eligible_at <= maintenant`), **compatibles** (règles ABO/Rh) et situés
   dans l'anneau courant `]rayon précédent, rayon]`.
3. Une offre par donneur est enregistrée puis poussée (`alert_offer`) et une
   notification est créée.
4. Sans réponse après `HEMORA_TIER_WAIT` (10 min en production, 60 s en démo),
   le rayon s'agrandit (`HEMORA_TIERS=5,10,20`).
5. Sans réponse après `HEMORA_SMS_AFTER` (4 min / 25 s), un SMS de secours est
   envoyé et l'offre passe en canal `sms`.
6. Dès qu'un donneur accepte, la demande passe en `donor_found`, les autres
   offres en attente sont annulées et les donneurs sont prévenus.
7. Si le dernier palier est épuisé, la demande passe en `exhausted` et
   l'hôpital est notifié.

## 8. Confidentialité

- Les résultats ne sont lisibles que par le donneur (mot de passe optionnel,
  PBKDF2-HMAC-SHA256, 120 000 itérations) et le personnel de son hôpital.
- Aucune notification ne contient un résultat : seulement « nouvelle
  information disponible ».
- Les enfants ne sont visibles que par le parent/tuteur et l'hôpital qui les
  suit.
- Les jetons de session sont opaques (256 bits) et révocables à la déconnexion.
- En production : TLS avec certificat d'une autorité reconnue, journal d'accès
  aux données de santé, et vérification de la loi camerounaise sur la protection
  des données personnelles.

## 9. Évolution

- `v` dans chaque enveloppe permet de faire coexister deux versions.
- Le serveur répond `unsupported` à une version qu'il ne connaît pas.
- Règle : on n'enlève jamais un champ, on l'ignore ; on ajoute des événements
  et des types, on n'en renomme pas.
- Toute modification de ce document doit être datée dans l'historique ci-dessous.

| Date | Version | Changement |
|---|---|---|
| Novembre 2026 | 1 | Version initiale (école) |
