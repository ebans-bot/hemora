-- =============================================================================
-- Hémora — schéma MySQL / MariaDB (WampServer)
-- =============================================================================
-- Modèle à DEUX acteurs : `client` (donneur potentiel) et `hospital`.
-- Voir docs/modifications-v2.md (décisions D1 à D8).
--
-- Conventions :
--   * identifiants opaques en texte (usr_..., req_..., hosp_...) : VARCHAR(64)
--   * horodatages en DATETIME(6), toujours en UTC
--   * moteur InnoDB (transactions, clés étrangères), utf8mb4 (accents, emoji)
--   * aucune donnée médicale nominative dans les vues publiques
--
-- Import :
--   phpMyAdmin → onglet « Importer » → ce fichier
--   ligne de commande : mysql -u root -p < docs/schema.sql
-- =============================================================================

SET NAMES utf8mb4;
SET time_zone = '+00:00';

CREATE DATABASE IF NOT EXISTS hemora
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE hemora;

SET FOREIGN_KEY_CHECKS = 0;

DROP VIEW  IF EXISTS donor_retention;
DROP VIEW  IF EXISTS hospital_kpis;
DROP VIEW  IF EXISTS active_requests;
DROP VIEW  IF EXISTS stock_overview;
DROP VIEW  IF EXISTS donors_public;

DROP TABLE IF EXISTS audit_log;
DROP TABLE IF EXISTS notifications;
DROP TABLE IF EXISTS reminders;
DROP TABLE IF EXISTS vaccinations;
DROP TABLE IF EXISTS children;
DROP TABLE IF EXISTS epidemic_alerts;
DROP TABLE IF EXISTS attestations;
DROP TABLE IF EXISTS lessons;
DROP TABLE IF EXISTS trainings;
DROP TABLE IF EXISTS quiz_attempt_lines;
DROP TABLE IF EXISTS quiz_attempts;
DROP TABLE IF EXISTS quiz_options;
DROP TABLE IF EXISTS quiz_questions;
DROP TABLE IF EXISTS quiz_themes;
DROP TABLE IF EXISTS campaigns;
DROP TABLE IF EXISTS courier_positions;
DROP TABLE IF EXISTS deliveries;
DROP TABLE IF EXISTS proposals;
DROP TABLE IF EXISTS test_results;
DROP TABLE IF EXISTS donations;
DROP TABLE IF EXISTS appointments;
DROP TABLE IF EXISTS alert_offers;
DROP TABLE IF EXISTS blood_requests;
DROP TABLE IF EXISTS subscriptions;
DROP TABLE IF EXISTS blood_stock;
DROP TABLE IF EXISTS hospital_qr_codes;
DROP TABLE IF EXISTS hospital_staff;
DROP TABLE IF EXISTS hospitals;
DROP TABLE IF EXISTS donor_profiles;
DROP TABLE IF EXISTS sms_codes;
DROP TABLE IF EXISTS sessions;
DROP TABLE IF EXISTS users;

SET FOREIGN_KEY_CHECKS = 1;

-- -----------------------------------------------------------------------------
-- Comptes et authentification
-- -----------------------------------------------------------------------------

-- Un compte par numéro de téléphone : soit un client (donneur potentiel), soit
-- un agent d'hôpital. Le numéro est l'identifiant de connexion (code SMS).
CREATE TABLE users (
    id         VARCHAR(64)  NOT NULL,
    phone      VARCHAR(20)  NOT NULL,
    role       ENUM('client','hospital') NOT NULL,
    full_name  VARCHAR(160) NOT NULL,
    status     ENUM('pending','active','rejected','blocked') NOT NULL DEFAULT 'active',
    created_at DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY users_phone_uq (phone),
    KEY users_role_status_idx (role, status),
    KEY users_created_at_idx (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Jetons de session obtenus après vérification du code SMS.
CREATE TABLE sessions (
    token      VARCHAR(128) NOT NULL,
    user_id    VARCHAR(64)  NOT NULL,
    created_at DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    expires_at DATETIME(6)  NOT NULL,
    ip_address VARCHAR(45)  NULL,
    user_agent VARCHAR(255) NULL,
    PRIMARY KEY (token),
    KEY sessions_user_idx (user_id),
    KEY sessions_expires_idx (expires_at),
    CONSTRAINT sessions_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Codes SMS à usage unique. Une ligne par demande, purgée après expiration.
CREATE TABLE sms_codes (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    phone       VARCHAR(20) NOT NULL,
    code_hash   VARCHAR(255) NOT NULL,
    attempts    TINYINT UNSIGNED NOT NULL DEFAULT 0,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    expires_at  DATETIME(6) NOT NULL,
    consumed_at DATETIME(6) NULL,
    PRIMARY KEY (id),
    KEY sms_codes_phone_idx (phone, created_at),
    KEY sms_codes_expires_idx (expires_at),
    CONSTRAINT sms_codes_attempts_chk CHECK (attempts <= 5)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Clients (donneurs potentiels)
-- -----------------------------------------------------------------------------

-- Profil médical et géographique. analyses_hash porte « sel:empreinte »
-- (PBKDF2-HMAC-SHA256, 120 000 tours) du mot de passe choisi par le client pour
-- consulter ses résultats : la colonne contient le sel et l'empreinte, jamais le
-- mot de passe.
CREATE TABLE donor_profiles (
    user_id          VARCHAR(64) NOT NULL,
    blood_group      ENUM('A','B','AB','O') NOT NULL,
    rh               ENUM('+','-') NOT NULL,
    birth_date       DATE NULL,
    weight_kg        DECIMAL(5,1) NULL,
    city             VARCHAR(120) NULL,
    lat              DOUBLE NOT NULL DEFAULT 0,
    lng              DOUBLE NOT NULL DEFAULT 0,
    available        TINYINT(1) NOT NULL DEFAULT 1,
    last_donation_at DATETIME(6) NULL,
    eligible_at      DATETIME(6) NULL,
    analyses_locked  TINYINT(1) NOT NULL DEFAULT 0,
    analyses_hash    VARCHAR(255) NULL,
    total_donations  INT NOT NULL DEFAULT 0,
    validated_by_qr  TINYINT(1) NOT NULL DEFAULT 0,
    preferred_center VARCHAR(160) NULL,
    updated_at       DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (user_id),
    KEY donor_profiles_match_idx (blood_group, rh, available),
    KEY donor_profiles_city_idx (city),
    CONSTRAINT donor_profiles_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT donor_profiles_weight_chk CHECK (weight_kg IS NULL OR weight_kg > 0),
    CONSTRAINT donor_profiles_total_chk CHECK (total_donations >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Hôpitaux, personnel et stock
-- -----------------------------------------------------------------------------

CREATE TABLE hospitals (
    id          VARCHAR(64)  NOT NULL,
    name        VARCHAR(160) NOT NULL,
    city        VARCHAR(120) NOT NULL,
    address     VARCHAR(255) NOT NULL DEFAULT '',
    phone       VARCHAR(20)  NOT NULL DEFAULT '',
    lat         DOUBLE NOT NULL DEFAULT 0,
    lng         DOUBLE NOT NULL DEFAULT 0,
    description TEXT NOT NULL,
    specialties JSON NOT NULL,
    programs    JSON NOT NULL,
    open_hours  VARCHAR(120) NOT NULL DEFAULT '',
    validated   TINYINT(1) NOT NULL DEFAULT 0,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY hospitals_city_idx (city),
    KEY hospitals_validated_idx (validated)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Rattachement d'un compte hôpital à un établissement. Un compte = un poste.
CREATE TABLE hospital_staff (
    user_id     VARCHAR(64) NOT NULL,
    hospital_id VARCHAR(64) NOT NULL,
    position    VARCHAR(120) NOT NULL DEFAULT '',
    PRIMARY KEY (user_id),
    KEY hospital_staff_hospital_idx (hospital_id),
    CONSTRAINT hospital_staff_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT hospital_staff_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Jetons QR des affiches de collecte. Le jeton est opaque et révocable.
CREATE TABLE hospital_qr_codes (
    token       VARCHAR(64) NOT NULL,
    hospital_id VARCHAR(64) NOT NULL,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    revoked_at  DATETIME(6) NULL,
    PRIMARY KEY (token),
    KEY hospital_qr_hospital_idx (hospital_id),
    CONSTRAINT hospital_qr_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Stock de poches par groupe sanguin. Clé naturelle : (hôpital, groupe, rh).
CREATE TABLE blood_stock (
    hospital_id VARCHAR(64) NOT NULL,
    blood_group ENUM('A','B','AB','O') NOT NULL,
    rh          ENUM('+','-') NOT NULL,
    units       INT NOT NULL DEFAULT 0,
    updated_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (hospital_id, blood_group, rh),
    KEY blood_stock_low_idx (hospital_id, units),
    CONSTRAINT blood_stock_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id) ON DELETE CASCADE,
    CONSTRAINT blood_stock_units_chk CHECK (units >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Abonnement d'un client à un hôpital via son QR code.
CREATE TABLE subscriptions (
    id          VARCHAR(64) NOT NULL,
    user_id     VARCHAR(64) NOT NULL,
    hospital_id VARCHAR(64) NOT NULL,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY subscriptions_user_hospital_uq (user_id, hospital_id),
    KEY subscriptions_hospital_idx (hospital_id),
    CONSTRAINT subscriptions_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT subscriptions_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Propositions du client (D2) : don ou collecte, validées par l'hôpital
-- -----------------------------------------------------------------------------

-- Le client prend l'initiative. Une proposition est toujours adressée à un
-- hôpital enregistré, et rien n'est planifié sans sa décision.
CREATE TABLE proposals (
    id             VARCHAR(64) NOT NULL,
    client_id      VARCHAR(64) NOT NULL,
    hospital_id    VARCHAR(64) NOT NULL,
    kind           ENUM('donation','campaign') NOT NULL,
    status         ENUM('pending','accepted','refused','cancelled') NOT NULL DEFAULT 'pending',

    -- Champs du formulaire, selon le type.
    blood_group    ENUM('A','B','AB','O') NULL,
    rh             ENUM('+','-') NULL,
    preferred_at   DATETIME(6) NULL,
    slot_hint      VARCHAR(80)  NOT NULL DEFAULT '',
    zone           VARCHAR(160) NOT NULL DEFAULT '',
    participants   INT NULL,
    message        VARCHAR(1000) NOT NULL DEFAULT '',

    -- Décision de l'hôpital.
    decision_note  VARCHAR(500) NOT NULL DEFAULT '',
    decided_by     VARCHAR(64) NULL,
    decided_at     DATETIME(6) NULL,

    -- Objets créés par l'acceptation.
    appointment_id VARCHAR(64) NULL,
    campaign_id    VARCHAR(64) NULL,

    created_at     DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    updated_at     DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),

    PRIMARY KEY (id),
    KEY proposals_hospital_queue_idx (hospital_id, status, created_at),
    KEY proposals_client_idx (client_id, created_at),
    KEY proposals_kind_idx (kind, status),
    CONSTRAINT proposals_client_fk FOREIGN KEY (client_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT proposals_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id) ON DELETE CASCADE,
    CONSTRAINT proposals_decider_fk FOREIGN KEY (decided_by) REFERENCES users (id) ON DELETE SET NULL,
    -- Une proposition de don porte un groupe sanguin ; une collecte porte une zone.
    CONSTRAINT proposals_donation_chk CHECK (
        kind <> 'donation' OR (blood_group IS NOT NULL AND rh IS NOT NULL)
    ),
    CONSTRAINT proposals_campaign_chk CHECK (
        kind <> 'campaign' OR zone <> ''
    ),
    CONSTRAINT proposals_participants_chk CHECK (participants IS NULL OR participants > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Demandes de sang et moteur d'alerte à rayon croissant
-- -----------------------------------------------------------------------------

CREATE TABLE blood_requests (
    id           VARCHAR(64) NOT NULL,
    hospital_id  VARCHAR(64) NOT NULL,
    created_by   VARCHAR(64) NOT NULL,
    blood_group  ENUM('A','B','AB','O') NOT NULL,
    rh           ENUM('+','-') NOT NULL,
    units        INT NOT NULL,
    urgency      ENUM('critical','urgent','planned') NOT NULL DEFAULT 'urgent',
    status       ENUM('searching','donor_found','fulfilled','cancelled','exhausted') NOT NULL DEFAULT 'searching',
    note         TEXT NOT NULL,
    radius_km    DECIMAL(6,1) NOT NULL DEFAULT 0,
    tier         SMALLINT NOT NULL DEFAULT 0,
    accepted     INT NOT NULL DEFAULT 0,
    -- Compte client rattaché à la demande (facultatif) : donne à la famille un
    -- accès en lecture à la demande. NULL quand le patient n'a pas de compte.
    patient_id   VARCHAR(64) NULL,
    patient_name VARCHAR(160) NOT NULL DEFAULT '',
    created_at   DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    updated_at   DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    closed_at    DATETIME(6) NULL,
    PRIMARY KEY (id),
    KEY blood_requests_open_idx (status, created_at),
    KEY blood_requests_hospital_idx (hospital_id, created_at),
    KEY blood_requests_group_idx (blood_group, rh, status),
    KEY blood_requests_patient_idx (patient_id),
    CONSTRAINT blood_requests_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id),
    CONSTRAINT blood_requests_creator_fk FOREIGN KEY (created_by) REFERENCES users (id),
    CONSTRAINT blood_requests_patient_fk FOREIGN KEY (patient_id) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT blood_requests_units_chk CHECK (units > 0),
    CONSTRAINT blood_requests_tier_chk CHECK (tier >= 0),
    CONSTRAINT blood_requests_accepted_chk CHECK (accepted >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Une offre = un client sollicité pour une demande, à un palier de rayon donné.
CREATE TABLE alert_offers (
    id           VARCHAR(64) NOT NULL,
    request_id   VARCHAR(64) NOT NULL,
    donor_id     VARCHAR(64) NOT NULL,
    tier         SMALLINT NOT NULL,
    radius_km    DECIMAL(6,1) NOT NULL,
    channel      ENUM('push','sms') NOT NULL,
    status       ENUM('sent','accepted','declined','expired','cancelled') NOT NULL DEFAULT 'sent',
    sent_at      DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    reminded_at  DATETIME(6) NULL,
    responded_at DATETIME(6) NULL,
    PRIMARY KEY (id),
    UNIQUE KEY alert_offers_request_donor_uq (request_id, donor_id),
    KEY alert_offers_request_idx (request_id, status),
    KEY alert_offers_donor_idx (donor_id, sent_at),
    CONSTRAINT alert_offers_request_fk FOREIGN KEY (request_id) REFERENCES blood_requests (id) ON DELETE CASCADE,
    CONSTRAINT alert_offers_donor_fk FOREIGN KEY (donor_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT alert_offers_tier_chk CHECK (tier >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Rendez-vous, dons et résultats d'analyses
-- -----------------------------------------------------------------------------

CREATE TABLE appointments (
    id            VARCHAR(64) NOT NULL,
    donor_id      VARCHAR(64) NOT NULL,
    hospital_id   VARCHAR(64) NOT NULL,
    scheduled_at  DATETIME(6) NOT NULL,
    status        ENUM('booked','checked_in','done','cancelled','no_show') NOT NULL DEFAULT 'booked',
    early_warning TINYINT(1) NOT NULL DEFAULT 0,
    -- Message libre du client au centre (repris de la proposition acceptée).
    note          VARCHAR(300) NOT NULL DEFAULT '',
    -- Proposition acceptée à l'origine du rendez-vous, NULL si réservé seul.
    proposal_id   VARCHAR(64) NULL,
    created_at    DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY appointments_slot_idx (hospital_id, scheduled_at),
    KEY appointments_donor_idx (donor_id, scheduled_at),
    KEY appointments_status_idx (status),
    CONSTRAINT appointments_donor_fk FOREIGN KEY (donor_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT appointments_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id),
    CONSTRAINT appointments_proposal_fk FOREIGN KEY (proposal_id) REFERENCES proposals (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE donations (
    id             VARCHAR(64) NOT NULL,
    donor_id       VARCHAR(64) NOT NULL,
    hospital_id    VARCHAR(64) NOT NULL,
    donated_at     DATETIME(6) NOT NULL,
    blood_group    ENUM('A','B','AB','O') NOT NULL,
    rh             ENUM('+','-') NOT NULL,
    appointment_id VARCHAR(64) NULL,
    status         VARCHAR(32) NOT NULL DEFAULT 'validated',
    PRIMARY KEY (id),
    KEY donations_donor_idx (donor_id, donated_at),
    KEY donations_hospital_idx (hospital_id, donated_at),
    CONSTRAINT donations_donor_fk FOREIGN KEY (donor_id) REFERENCES users (id),
    CONSTRAINT donations_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id),
    CONSTRAINT donations_appointment_fk FOREIGN KEY (appointment_id) REFERENCES appointments (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Résultats biologiques : données de santé sensibles, accès soignant + client.
CREATE TABLE test_results (
    id          VARCHAR(64) NOT NULL,
    donation_id VARCHAR(64) NOT NULL,
    donor_id    VARCHAR(64) NOT NULL,
    hospital_id VARCHAR(64) NOT NULL,
    hiv         ENUM('négatif','positif','indéterminé') NOT NULL DEFAULT 'négatif',
    hepatitis_b ENUM('négatif','positif','indéterminé') NOT NULL DEFAULT 'négatif',
    hepatitis_c ENUM('négatif','positif','indéterminé') NOT NULL DEFAULT 'négatif',
    syphilis    ENUM('négatif','positif','indéterminé') NOT NULL DEFAULT 'négatif',
    malaria     ENUM('négatif','positif','indéterminé') NOT NULL DEFAULT 'négatif',
    hemoglobin  DECIMAL(4,1) NULL,
    notes       TEXT NOT NULL,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY test_results_donor_idx (donor_id, created_at),
    KEY test_results_donation_idx (donation_id),
    CONSTRAINT test_results_donation_fk FOREIGN KEY (donation_id) REFERENCES donations (id) ON DELETE CASCADE,
    CONSTRAINT test_results_donor_fk FOREIGN KEY (donor_id) REFERENCES users (id),
    CONSTRAINT test_results_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id),
    CONSTRAINT test_results_hb_chk CHECK (hemoglobin IS NULL OR hemoglobin > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Campagnes de dépistage et de collecte
-- -----------------------------------------------------------------------------

CREATE TABLE campaigns (
    id             VARCHAR(64) NOT NULL,
    hospital_id    VARCHAR(64) NOT NULL,
    title          VARCHAR(200) NOT NULL,
    theme          VARCHAR(80) NOT NULL,
    audience       JSON NOT NULL,
    description    TEXT NOT NULL,
    location       VARCHAR(255) NOT NULL DEFAULT '',
    starts_at      DATETIME(6) NOT NULL,
    ends_at        DATETIME(6) NOT NULL,
    free_screening TINYINT(1) NOT NULL DEFAULT 1,
    image_url      VARCHAR(500) NULL,
    proposal_id    VARCHAR(64) NULL,
    created_at     DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY campaigns_dates_idx (starts_at, ends_at),
    KEY campaigns_hospital_idx (hospital_id),
    CONSTRAINT campaigns_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id) ON DELETE CASCADE,
    CONSTRAINT campaigns_proposal_fk FOREIGN KEY (proposal_id) REFERENCES proposals (id) ON DELETE SET NULL,
    CONSTRAINT campaigns_dates_chk CHECK (ends_at >= starts_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Quiz et formations
-- -----------------------------------------------------------------------------

CREATE TABLE quiz_themes (
    id          VARCHAR(64) NOT NULL,
    title       VARCHAR(200) NOT NULL,
    description TEXT NOT NULL,
    PRIMARY KEY (id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE quiz_questions (
    id          VARCHAR(64) NOT NULL,
    theme_id    VARCHAR(64) NOT NULL,
    prompt      VARCHAR(500) NOT NULL,
    explanation TEXT NOT NULL,
    position    INT NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY quiz_questions_theme_idx (theme_id, position),
    CONSTRAINT quiz_questions_theme_fk FOREIGN KEY (theme_id) REFERENCES quiz_themes (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE quiz_options (
    id           VARCHAR(64) NOT NULL,
    question_id  VARCHAR(64) NOT NULL,
    label        VARCHAR(300) NOT NULL,
    position     INT NOT NULL DEFAULT 0,
    is_correct   TINYINT(1) NOT NULL DEFAULT 0,
    -- NULL quand l'option est fausse, 1 quand elle est juste : l'index unique
    -- garantit alors une seule bonne réponse par question.
    correct_flag TINYINT GENERATED ALWAYS AS (CASE WHEN is_correct = 1 THEN 1 ELSE NULL END) STORED,
    PRIMARY KEY (id),
    KEY quiz_options_question_idx (question_id, position),
    UNIQUE KEY quiz_options_one_correct_uq (question_id, correct_flag),
    CONSTRAINT quiz_options_question_fk FOREIGN KEY (question_id) REFERENCES quiz_questions (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE quiz_attempts (
    id         VARCHAR(64) NOT NULL,
    user_id    VARCHAR(64) NOT NULL,
    theme_id   VARCHAR(64) NOT NULL,
    score      INT NOT NULL DEFAULT 0,
    total      INT NOT NULL DEFAULT 0,
    passed     TINYINT(1) NOT NULL DEFAULT 0,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY quiz_attempts_user_idx (user_id, created_at),
    CONSTRAINT quiz_attempts_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT quiz_attempts_theme_fk FOREIGN KEY (theme_id) REFERENCES quiz_themes (id) ON DELETE CASCADE,
    CONSTRAINT quiz_attempts_score_chk CHECK (score >= 0),
    CONSTRAINT quiz_attempts_total_chk CHECK (total >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE quiz_attempt_lines (
    attempt_id     VARCHAR(64) NOT NULL,
    question_id    VARCHAR(64) NOT NULL,
    your_option_id VARCHAR(64) NULL,
    correct        TINYINT(1) NOT NULL DEFAULT 0,
    PRIMARY KEY (attempt_id, question_id),
    CONSTRAINT quiz_attempt_lines_attempt_fk FOREIGN KEY (attempt_id) REFERENCES quiz_attempts (id) ON DELETE CASCADE,
    CONSTRAINT quiz_attempt_lines_question_fk FOREIGN KEY (question_id) REFERENCES quiz_questions (id) ON DELETE CASCADE,
    CONSTRAINT quiz_attempt_lines_option_fk FOREIGN KEY (your_option_id) REFERENCES quiz_options (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE trainings (
    id          VARCHAR(64) NOT NULL,
    title       VARCHAR(200) NOT NULL,
    theme       VARCHAR(80) NOT NULL,
    description TEXT NOT NULL,
    published   TINYINT(1) NOT NULL DEFAULT 0,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY trainings_published_idx (published)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE lessons (
    id          VARCHAR(64) NOT NULL,
    training_id VARCHAR(64) NOT NULL,
    title       VARCHAR(200) NOT NULL,
    body        TEXT NOT NULL,
    image_url   VARCHAR(500) NULL,
    position    INT NOT NULL DEFAULT 0,
    PRIMARY KEY (id),
    KEY lessons_training_idx (training_id, position),
    CONSTRAINT lessons_training_fk FOREIGN KEY (training_id) REFERENCES trainings (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE attestations (
    id          VARCHAR(64) NOT NULL,
    user_id     VARCHAR(64) NOT NULL,
    training_id VARCHAR(64) NOT NULL,
    reference   VARCHAR(64) NOT NULL,
    issued_at   DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY attestations_reference_uq (reference),
    UNIQUE KEY attestations_user_training_uq (user_id, training_id),
    KEY attestations_user_idx (user_id, issued_at),
    CONSTRAINT attestations_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT attestations_training_fk FOREIGN KEY (training_id) REFERENCES trainings (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Alertes épidémiques (file de validation)
-- -----------------------------------------------------------------------------

CREATE TABLE epidemic_alerts (
    id           VARCHAR(64) NOT NULL,
    disease      VARCHAR(120) NOT NULL,
    zone         VARCHAR(120) NOT NULL,
    level        ENUM('info','warning','emergency') NOT NULL DEFAULT 'info',
    title        VARCHAR(200) NOT NULL,
    body         TEXT NOT NULL,
    image_url    VARCHAR(500) NULL,
    source_name  VARCHAR(160) NOT NULL,
    source_url   VARCHAR(500) NOT NULL,
    status       ENUM('pending','published','rejected') NOT NULL DEFAULT 'pending',
    published_at DATETIME(6) NULL,
    validated_by VARCHAR(64) NULL,
    created_at   DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY epidemic_alerts_queue_idx (status, created_at),
    KEY epidemic_alerts_zone_idx (zone, published_at),
    CONSTRAINT epidemic_alerts_validator_fk FOREIGN KEY (validated_by) REFERENCES users (id) ON DELETE SET NULL,
    -- MySQL 9 interdit de rappeler dans un CHECK une colonne visée par une clé
    -- étrangère ON DELETE SET NULL : le validateur est exigé par le serveur.
    CONSTRAINT epidemic_alerts_publish_chk CHECK (
        status <> 'published' OR published_at IS NOT NULL
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Module mère-enfant
-- -----------------------------------------------------------------------------

CREATE TABLE children (
    id          VARCHAR(64) NOT NULL,
    guardian_id VARCHAR(64) NOT NULL,
    full_name   VARCHAR(160) NOT NULL,
    birth_date  DATE NOT NULL,
    sex         ENUM('F','M') NOT NULL,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY children_guardian_idx (guardian_id),
    CONSTRAINT children_guardian_fk FOREIGN KEY (guardian_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE vaccinations (
    id              VARCHAR(64) NOT NULL,
    child_id        VARCHAR(64) NOT NULL,
    hospital_id     VARCHAR(64) NOT NULL,
    vaccine         VARCHAR(120) NOT NULL,
    dose_number     INT NOT NULL DEFAULT 1,
    administered_at DATETIME(6) NOT NULL,
    next_due_at     DATETIME(6) NULL,
    notes           TEXT NOT NULL,
    PRIMARY KEY (id),
    KEY vaccinations_child_idx (child_id, administered_at),
    KEY vaccinations_due_idx (next_due_at),
    CONSTRAINT vaccinations_child_fk FOREIGN KEY (child_id) REFERENCES children (id) ON DELETE CASCADE,
    CONSTRAINT vaccinations_hospital_fk FOREIGN KEY (hospital_id) REFERENCES hospitals (id),
    CONSTRAINT vaccinations_dose_chk CHECK (dose_number > 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE reminders (
    id       VARCHAR(64) NOT NULL,
    user_id  VARCHAR(64) NOT NULL,
    child_id VARCHAR(64) NULL,
    kind     VARCHAR(40) NOT NULL,
    message  VARCHAR(500) NOT NULL,
    due_at   DATETIME(6) NOT NULL,
    status   ENUM('pending','sent','cancelled') NOT NULL DEFAULT 'pending',
    sent_at  DATETIME(6) NULL,
    PRIMARY KEY (id),
    KEY reminders_due_idx (due_at, status),
    KEY reminders_user_idx (user_id, due_at),
    CONSTRAINT reminders_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT reminders_child_fk FOREIGN KEY (child_id) REFERENCES children (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Notifications et journal d'audit
-- -----------------------------------------------------------------------------

CREATE TABLE notifications (
    id         VARCHAR(64) NOT NULL,
    user_id    VARCHAR(64) NOT NULL,
    kind       VARCHAR(40) NOT NULL,
    title      VARCHAR(200) NOT NULL,
    body       VARCHAR(500) NOT NULL,
    is_read    TINYINT(1) NOT NULL DEFAULT 0,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY notifications_unread_idx (user_id, is_read, created_at),
    CONSTRAINT notifications_user_fk FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Journal des actions sensibles (validation d'alerte, décision de proposition,
-- don enregistré...). Alimenté par l'application, jamais modifié par les clients.
CREATE TABLE audit_log (
    id          BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    actor_id    VARCHAR(64) NULL,
    action      VARCHAR(80) NOT NULL,
    entity_type VARCHAR(60) NOT NULL,
    entity_id   VARCHAR(64) NOT NULL,
    detail      JSON NULL,
    created_at  DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    KEY audit_log_entity_idx (entity_type, entity_id, created_at),
    KEY audit_log_actor_idx (actor_id, created_at),
    CONSTRAINT audit_log_actor_fk FOREIGN KEY (actor_id) REFERENCES users (id) ON DELETE SET NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- -----------------------------------------------------------------------------
-- Mise à jour automatique des horodatages
-- -----------------------------------------------------------------------------

DROP TRIGGER IF EXISTS donor_profiles_touch;
DROP TRIGGER IF EXISTS blood_stock_touch;
DROP TRIGGER IF EXISTS blood_requests_touch;
DROP TRIGGER IF EXISTS proposals_touch;

CREATE TRIGGER donor_profiles_touch BEFORE UPDATE ON donor_profiles
FOR EACH ROW SET NEW.updated_at = CURRENT_TIMESTAMP(6);

CREATE TRIGGER blood_stock_touch BEFORE UPDATE ON blood_stock
FOR EACH ROW SET NEW.updated_at = CURRENT_TIMESTAMP(6);

CREATE TRIGGER blood_requests_touch BEFORE UPDATE ON blood_requests
FOR EACH ROW SET NEW.updated_at = CURRENT_TIMESTAMP(6);

CREATE TRIGGER proposals_touch BEFORE UPDATE ON proposals
FOR EACH ROW SET NEW.updated_at = CURRENT_TIMESTAMP(6);

-- -----------------------------------------------------------------------------
-- Vues de lecture (privacy by design)
-- -----------------------------------------------------------------------------

-- Vue publique des donneurs disponibles : ni nom, ni téléphone, ni date de
-- naissance, ni mot de passe d'analyses. Seuls le groupe et une position
-- arrondie (~1 km) sortent du serveur pour le calcul de distance.
CREATE VIEW donors_public AS
SELECT user_id,
       blood_group,
       rh,
       city,
       ROUND(lat, 2) AS lat,
       ROUND(lng, 2) AS lng,
       available,
       eligible_at
FROM donor_profiles
WHERE available = 1;

-- Vue opérationnelle du stock avec le drapeau « niveau bas » calculé.
CREATE VIEW stock_overview AS
SELECT s.hospital_id,
       h.name AS hospital,
       s.blood_group,
       s.rh,
       s.units,
       s.updated_at,
       (s.units <= 3) AS low_level
FROM blood_stock s
JOIN hospitals h ON h.id = s.hospital_id;

-- Demandes actives avec le nom de l'établissement, pour le tableau de bord.
CREATE VIEW active_requests AS
SELECT r.*, h.name AS hospital
FROM blood_requests r
JOIN hospitals h ON h.id = r.hospital_id
WHERE r.status IN ('searching', 'donor_found');

-- -----------------------------------------------------------------------------
-- Vues d'indicateurs (D7) — tableau de bord hôpital et fidélisation
-- -----------------------------------------------------------------------------

-- Une ligne par hôpital : ce que l'hôpital doit voir en ouvrant l'application.
-- Les sous-requêtes sont indexées (subscriptions, donations, proposals).
CREATE VIEW hospital_kpis AS
SELECT h.id   AS hospital_id,
       h.name AS hospital,
       (SELECT COUNT(*) FROM subscriptions s WHERE s.hospital_id = h.id) AS subscribers,
       (SELECT COUNT(*) FROM subscriptions s
         WHERE s.hospital_id = h.id
           AND s.created_at >= DATE_FORMAT(CURRENT_DATE, '%Y-%m-01')) AS subscribers_new_month,
       (SELECT COUNT(*) FROM donations d WHERE d.hospital_id = h.id) AS donations_total,
       (SELECT COUNT(*) FROM donations d
         WHERE d.hospital_id = h.id
           AND d.donated_at >= DATE_FORMAT(CURRENT_DATE, '%Y-%m-01')) AS donations_month,
       (SELECT COUNT(DISTINCT d.donor_id) FROM donations d WHERE d.hospital_id = h.id) AS donors_total,
       (SELECT COUNT(*) FROM blood_requests r
         WHERE r.hospital_id = h.id AND r.status = 'searching') AS requests_open,
       (SELECT COUNT(*) FROM proposals p
         WHERE p.hospital_id = h.id AND p.status = 'pending') AS proposals_pending,
       (SELECT COUNT(*) FROM campaigns c
         WHERE c.hospital_id = h.id AND c.ends_at >= NOW()) AS campaigns_active,
       (SELECT COALESCE(SUM(st.units), 0) FROM blood_stock st WHERE st.hospital_id = h.id) AS units_total,
       (SELECT COUNT(*) FROM blood_stock st
         WHERE st.hospital_id = h.id AND st.units <= 3) AS groups_low
FROM hospitals h;

-- Fidélisation : part des abonnés ayant donné plus d'une fois. C'est
-- l'indicateur que les données CNTS désignent comme le vrai levier
-- (plus de 90 % de dons familiaux, donneurs qui ne reviennent pas).
CREATE VIEW donor_retention AS
SELECT sub.hospital_id,
       COUNT(*) AS subscribers,
       SUM(CASE WHEN COALESCE(d.n, 0) > 1 THEN 1 ELSE 0 END) AS repeat_donors,
       ROUND(100 * SUM(CASE WHEN COALESCE(d.n, 0) > 1 THEN 1 ELSE 0 END)
             / NULLIF(COUNT(*), 0), 1) AS retention_pct
FROM subscriptions sub
LEFT JOIN (
    SELECT donor_id, COUNT(*) AS n
    FROM donations
    GROUP BY donor_id
) d ON d.donor_id = sub.user_id
GROUP BY sub.hospital_id;

-- =============================================================================
-- Notes d'exploitation
-- =============================================================================
-- 1. Rétention : notifications 6 mois, audit_log 5 ans, sms_codes 24 h. Un
--    événement planifié MySQL peut purger.
-- 2. Sauvegarde : mysqldump quotidien de la base hemora ; conserver aussi les
--    journaux binaires pour une restauration à un instant précis.
-- 3. Rôles : hemora_app (lecture/écriture applicative), hemora_readonly
--    (reporting), hemora_migrator (DDL).
-- 4. Collation utf8mb4_unicode_ci : accents français et noms camerounais
--    correctement triés et comparés.
-- 5. Les vues donors_public, stock_overview, active_requests, hospital_kpis et
--    donor_retention sont en lecture seule ; elles ne remplacent pas les règles
--    d'accès appliquées par le serveur Go.
-- =============================================================================
