-- =============================================================================
-- Migration — colonne appointments.note
-- =============================================================================
-- Le protocole `appointment_create` accepte un message libre du client au
-- centre (`note`). Le champ existait dans l'API et dans le formulaire Flutter
-- mais aucune colonne ne le persistait : il était silencieusement perdu.
--
-- À exécuter une seule fois sur une base `hemora` déjà créée avec l'ancien
-- schéma. Une base réimportée depuis docs/schema.sql possède déjà la colonne.
--
--   mysql -u root -p hemora < docs/migration-appointments-note.sql
-- =============================================================================

USE hemora;

ALTER TABLE appointments
    ADD COLUMN note VARCHAR(300) NOT NULL DEFAULT '' AFTER early_warning;
