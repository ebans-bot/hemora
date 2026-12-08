package store

// Persistance MySQL (docs/modifications-v2.md, D4).
//
// Le domaine reste en mémoire — c'est lui qui porte les règles métier (moteur
// d'alerte, éligibilité, confidentialité des analyses) — et la base est la
// source de vérité au repos : elle est chargée au démarrage, puis réécrite dans
// une transaction après chaque mutation. Le volume d'une instance Hémora
// (quelques centaines de lignes) rend cette écriture complète raisonnable, et
// elle garantit qu'aucune table ne peut diverger des autres. Les indicateurs du
// tableau de bord hôpital, eux, sont calculés par les vues SQL (hospital_kpis,
// donor_retention) : la base n'est pas un simple miroir, elle répond aux
// questions analytiques.

import (
	"crypto/sha256"
	"database/sql"
	"encoding/json"
	"fmt"
	"time"

	_ "github.com/go-sql-driver/mysql" // driver MySQL
)

// tables lists every table written by the server, in insertion order: parents
// before children, so foreign keys are always satisfied. Deletion walks the
// same slice in reverse. Each entry must have exactly one loader in
// mysql_load.go and one INSERT in writeAll: the three lists are kept identical
// (28 tables), which is what keeps the layer coherent.
var tables = []string{
	"users",
	"sessions",
	"hospitals",
	"donor_profiles",
	"hospital_staff",
	"hospital_qr_codes",
	"blood_stock",
	"subscriptions",
	"proposals",
	"blood_requests",
	"alert_offers",
	"appointments",
	"donations",
	"test_results",
	"campaigns",
	"quiz_themes",
	"quiz_questions",
	"quiz_options",
	"quiz_attempts",
	"quiz_attempt_lines",
	"trainings",
	"lessons",
	"attestations",
	"epidemic_alerts",
	"children",
	"vaccinations",
	"reminders",
	"notifications",
}

// OpenMySQL connects to MySQL, loads the current state, and seeds the demo
// dataset when the database has no account yet.
func OpenMySQL(dsn string, mode SeedMode) (*DB, error) {
	sqlDB, err := sql.Open("mysql", dsn)
	if err != nil {
		return nil, fmt.Errorf("connexion MySQL: %w", err)
	}
	sqlDB.SetMaxOpenConns(8)
	sqlDB.SetConnMaxLifetime(30 * time.Minute)
	if err := sqlDB.Ping(); err != nil {
		_ = sqlDB.Close()
		return nil, fmt.Errorf("base MySQL injoignable: %w", err)
	}

	db := &DB{Data: newData(), sqlDB: sqlDB}
	if err := db.load(); err != nil {
		_ = sqlDB.Close()
		return nil, err
	}

	// Le jeu de démonstration n'est écrit que dans une base vide : une base
	// existante n'est jamais re-semée. seed() gère déjà SeedNone et SeedBase.
	if len(db.Data.Users) == 0 {
		seed(db.Data, mode)
	}
	if err := db.saveLocked(); err != nil {
		_ = sqlDB.Close()
		return nil, err
	}
	return db, nil
}

// Close releases the MySQL connection pool.
func (db *DB) Close() error {
	if db.sqlDB == nil {
		return nil
	}
	return db.sqlDB.Close()
}

// saveMySQLLocked rewrites the whole dataset in one transaction. The caller
// holds db.mu. Unchanged states are skipped, so a periodic engine sweep that
// changes nothing costs nothing.
func (db *DB) saveMySQLLocked() error {
	payload, err := json.Marshal(db.Data)
	if err != nil {
		return err
	}
	sum := sha256.Sum256(payload)
	if sum == db.stateHash {
		return nil
	}

	tx, err := db.sqlDB.Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	// Les suppressions suivent l'ordre inverse des dépendances (enfants
	// d'abord) : les clés étrangères restent actives pendant toute la
	// transaction et aucune bascule de session ne peut fuir dans le pool.
	for i := len(tables) - 1; i >= 0; i-- {
		if _, err := tx.Exec("DELETE FROM " + tables[i]); err != nil {
			return fmt.Errorf("vidage de %s: %w", tables[i], err)
		}
	}

	if err := db.writeAll(tx); err != nil {
		return err
	}
	if err := tx.Commit(); err != nil {
		return err
	}
	db.stateHash = sum
	return nil
}

// writeAll inserts every entity of the in-memory dataset.
func (db *DB) writeAll(tx *sql.Tx) error {
	d := db.Data
	const userCols = "id, phone, role, full_name, status, created_at"
	for _, u := range d.Users {
		if _, err := tx.Exec("INSERT INTO users ("+userCols+") VALUES (?,?,?,?,?,?)",
			u.ID, u.Phone, u.Role, u.FullName, u.Status, u.CreatedAt); err != nil {
			return fmt.Errorf("users: %w", err)
		}
	}
	for _, s := range d.Sessions {
		if _, err := tx.Exec("INSERT INTO sessions (token, user_id, created_at, expires_at) VALUES (?,?,?,?)",
			s.Token, s.UserID, s.CreatedAt, s.ExpiresAt); err != nil {
			return fmt.Errorf("sessions: %w", err)
		}
	}
	for _, h := range d.Hospitals {
		spec, _ := json.Marshal(h.Specialties)
		prog, _ := json.Marshal(h.Programs)
		if _, err := tx.Exec(`INSERT INTO hospitals
			(id, name, city, address, phone, lat, lng, description, specialties, programs, open_hours, validated)
			VALUES (?,?,?,?,?,?,?,?,?,?,?,?)`,
			h.ID, h.Name, h.City, h.Address, h.Phone, h.Lat, h.Lng, h.Description,
			string(spec), string(prog), h.OpenHours, h.Validated); err != nil {
			return fmt.Errorf("hospitals: %w", err)
		}
	}
	for _, p := range d.Donors {
		if _, err := tx.Exec(`INSERT INTO donor_profiles
			(user_id, blood_group, rh, birth_date, weight_kg, city, lat, lng, available,
			 last_donation_at, eligible_at, analyses_locked, analyses_hash,
			 total_donations, validated_by_qr, preferred_center)
			VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
			p.UserID, p.BloodGroup, p.Rh, p.BirthDate, orNull(p.WeightKg), orNull(p.City), p.Lat, p.Lng, p.Available,
			p.LastDonationAt, p.EligibleAt, p.AnalysesLocked, orNull(p.AnalysesHash),
			p.TotalDonations, p.ValidatedByQR, orNull(p.PreferredCenter)); err != nil {
			return fmt.Errorf("donor_profiles: %w", err)
		}
	}
	for _, s := range d.Staff {
		if _, err := tx.Exec("INSERT INTO hospital_staff (user_id, hospital_id, position) VALUES (?,?,?)",
			s.UserID, s.HospitalID, s.Position); err != nil {
			return fmt.Errorf("hospital_staff: %w", err)
		}
	}
	for token, hospitalID := range d.QRCodes {
		if _, err := tx.Exec("INSERT INTO hospital_qr_codes (token, hospital_id) VALUES (?,?)",
			token, hospitalID); err != nil {
			return fmt.Errorf("hospital_qr_codes: %w", err)
		}
	}
	for _, item := range d.Stock {
		if _, err := tx.Exec("INSERT INTO blood_stock (hospital_id, blood_group, rh, units, updated_at) VALUES (?,?,?,?,?)",
			item.HospitalID, item.BloodGroup, item.Rh, item.Units, item.UpdatedAt); err != nil {
			return fmt.Errorf("blood_stock: %w", err)
		}
	}
	for _, s := range d.Subs {
		if _, err := tx.Exec("INSERT INTO subscriptions (id, user_id, hospital_id, created_at) VALUES (?,?,?,?)",
			s.ID, s.UserID, s.HospitalID, s.CreatedAt); err != nil {
			return fmt.Errorf("subscriptions: %w", err)
		}
	}
	for _, p := range d.Proposals {
		if _, err := tx.Exec(`INSERT INTO proposals
			(id, client_id, hospital_id, kind, status, blood_group, rh, preferred_at, slot_hint,
			 zone, participants, message, decision_note, decided_by, decided_at, appointment_id,
			 campaign_id, created_at)
			VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
			p.ID, p.ClientID, p.HospitalID, p.Kind, p.Status, orNull(p.BloodGroup), orNull(p.Rh),
			p.PreferredAt, p.SlotHint, p.Zone, orNull(p.Participants), p.Message,
			p.DecisionNote, orNull(p.DecidedBy), p.DecidedAt, orNull(p.AppointmentID),
			orNull(p.CampaignID), p.CreatedAt); err != nil {
			return fmt.Errorf("proposals: %w", err)
		}
	}
	for _, r := range d.Requests {
		if _, err := tx.Exec(`INSERT INTO blood_requests
			(id, hospital_id, created_by, blood_group, rh, units, urgency, status, note,
			 radius_km, tier, accepted, patient_id, patient_name, created_at, updated_at, closed_at)
			VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
			r.ID, r.HospitalID, r.CreatedBy, r.BloodGroup, r.Rh, r.Units, r.Urgency, r.Status,
			r.Note, r.RadiusKm, r.Tier, r.Accepted, orNull(r.PatientID), r.PatientName,
			r.CreatedAt, r.UpdatedAt, r.ClosedAt); err != nil {
			return fmt.Errorf("blood_requests: %w", err)
		}
	}
	for _, o := range d.Offers {
		if _, err := tx.Exec(`INSERT INTO alert_offers
			(id, request_id, donor_id, tier, radius_km, channel, status, sent_at, reminded_at, responded_at)
			VALUES (?,?,?,?,?,?,?,?,?,?)`,
			o.ID, o.RequestID, o.DonorID, o.Tier, o.RadiusKm, o.Channel, o.Status,
			o.SentAt, o.RemindedAt, o.RespondAt); err != nil {
			return fmt.Errorf("alert_offers: %w", err)
		}
	}
	for _, a := range d.Appointments {
		if _, err := tx.Exec(`INSERT INTO appointments
			(id, donor_id, hospital_id, scheduled_at, status, early_warning, note, proposal_id, created_at)
			VALUES (?,?,?,?,?,?,?,?,?)`,
			a.ID, a.DonorID, a.HospitalID, a.ScheduledAt, a.Status, a.EarlyWarning,
			a.Note, orNull(a.ProposalID), a.CreatedAt); err != nil {
			return fmt.Errorf("appointments: %w", err)
		}
	}
	for _, dn := range d.Donations {
		if _, err := tx.Exec(`INSERT INTO donations
			(id, donor_id, hospital_id, donated_at, blood_group, rh, appointment_id, status)
			VALUES (?,?,?,?,?,?,?,?)`,
			dn.ID, dn.DonorID, dn.HospitalID, dn.DonatedAt, dn.BloodGroup, dn.Rh,
			orNull(dn.Appointment), dn.Status); err != nil {
			return fmt.Errorf("donations: %w", err)
		}
	}
	for _, r := range d.Results {
		if _, err := tx.Exec(`INSERT INTO test_results
			(id, donation_id, donor_id, hospital_id, hiv, hepatitis_b, hepatitis_c, syphilis,
			 malaria, hemoglobin, notes, created_at)
			VALUES (?,?,?,?,?,?,?,?,?,?,?,?)`,
			r.ID, r.DonationID, r.DonorID, r.HospitalID, r.HIV, r.HepatitisB, r.HepatitisC,
			r.Syphilis, r.Malaria, orNull(r.Hemoglobin), r.Notes, r.CreatedAt); err != nil {
			return fmt.Errorf("test_results: %w", err)
		}
	}
	for _, c := range d.Campaigns {
		aud, _ := json.Marshal(c.Audience)
		if _, err := tx.Exec(`INSERT INTO campaigns
			(id, hospital_id, title, theme, audience, description, location, starts_at, ends_at,
			 free_screening, image_url, proposal_id, created_at)
			VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)`,
			c.ID, c.HospitalID, c.Title, c.Theme, string(aud), c.Description, c.Location,
			c.StartsAt, c.EndsAt, c.FreeScreening, orNull(c.ImageURL), orNull(c.ProposalID),
			c.CreatedAt); err != nil {
			return fmt.Errorf("campaigns: %w", err)
		}
	}
	for _, t := range d.QuizThemes {
		if _, err := tx.Exec("INSERT INTO quiz_themes (id, title, description) VALUES (?,?,?)",
			t.ID, t.Title, t.Description); err != nil {
			return fmt.Errorf("quiz_themes: %w", err)
		}
	}
	for _, q := range d.QuizQuestions {
		if _, err := tx.Exec(`INSERT INTO quiz_questions (id, theme_id, prompt, explanation, position)
			VALUES (?,?,?,?,?)`,
			q.ID, q.ThemeID, q.Prompt, q.Explanation, q.Position); err != nil {
			return fmt.Errorf("quiz_questions: %w", err)
		}
		for _, o := range q.Options {
			correct := d.QuizCorrect[q.ID] == o.ID
			if _, err := tx.Exec(`INSERT INTO quiz_options (id, question_id, label, position, is_correct)
				VALUES (?,?,?,?,?)`, o.ID, o.QuestionID, o.Label, o.Position, correct); err != nil {
				return fmt.Errorf("quiz_options: %w", err)
			}
		}
	}
	for _, a := range d.QuizAttempts {
		if _, err := tx.Exec(`INSERT INTO quiz_attempts
			(id, user_id, theme_id, score, total, passed, created_at) VALUES (?,?,?,?,?,?,?)`,
			a.ID, a.UserID, a.ThemeID, a.Score, a.Total, a.Passed, a.CreatedAt); err != nil {
			return fmt.Errorf("quiz_attempts: %w", err)
		}
		for _, l := range a.Lines {
			if _, err := tx.Exec(`INSERT INTO quiz_attempt_lines
				(attempt_id, question_id, your_option_id, correct) VALUES (?,?,?,?)`,
				a.ID, l.QuestionID, orNull(l.YourOption), l.Correct); err != nil {
				return fmt.Errorf("quiz_attempt_lines: %w", err)
			}
		}
	}
	for _, t := range d.Trainings {
		if _, err := tx.Exec(`INSERT INTO trainings
			(id, title, theme, description, published) VALUES (?,?,?,?,?)`,
			t.ID, t.Title, t.Theme, t.Description, t.Published); err != nil {
			return fmt.Errorf("trainings: %w", err)
		}
	}
	for _, l := range d.Lessons {
		if _, err := tx.Exec(`INSERT INTO lessons
			(id, training_id, title, body, image_url, position) VALUES (?,?,?,?,?,?)`,
			l.ID, l.TrainingID, l.Title, l.Body, orNull(l.ImageURL), l.Position); err != nil {
			return fmt.Errorf("lessons: %w", err)
		}
	}
	for _, a := range d.Attestations {
		if _, err := tx.Exec(`INSERT INTO attestations
			(id, user_id, training_id, reference, issued_at) VALUES (?,?,?,?,?)`,
			a.ID, a.UserID, a.TrainingID, a.Reference, a.IssuedAt); err != nil {
			return fmt.Errorf("attestations: %w", err)
		}
	}
	for _, e := range d.Epidemics {
		if _, err := tx.Exec(`INSERT INTO epidemic_alerts
			(id, disease, zone, level, title, body, image_url, source_name, source_url,
			 status, published_at, validated_by, created_at)
			VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)`,
			e.ID, e.Disease, e.Zone, e.Level, e.Title, e.Body, orNull(e.ImageURL),
			e.SourceName, e.SourceURL, e.Status, e.PublishedAt, orNull(e.ValidatedBy),
			e.CreatedAt); err != nil {
			return fmt.Errorf("epidemic_alerts: %w", err)
		}
	}
	for _, c := range d.Children {
		if _, err := tx.Exec(`INSERT INTO children
			(id, guardian_id, full_name, birth_date, sex, created_at) VALUES (?,?,?,?,?,?)`,
			c.ID, c.GuardianID, c.FullName, c.BirthDate, c.Sex, c.CreatedAt); err != nil {
			return fmt.Errorf("children: %w", err)
		}
	}
	for _, v := range d.Vaccinations {
		if _, err := tx.Exec(`INSERT INTO vaccinations
			(id, child_id, hospital_id, vaccine, dose_number, administered_at, next_due_at, notes)
			VALUES (?,?,?,?,?,?,?,?)`,
			v.ID, v.ChildID, v.HospitalID, v.Vaccine, v.DoseNumber, v.AdministeredAt,
			v.NextDueAt, v.Notes); err != nil {
			return fmt.Errorf("vaccinations: %w", err)
		}
	}
	for _, r := range d.Reminders {
		if _, err := tx.Exec(`INSERT INTO reminders
			(id, user_id, child_id, kind, message, due_at, status, sent_at)
			VALUES (?,?,?,?,?,?,?,?)`,
			r.ID, r.UserID, orNull(r.ChildID), r.Kind, r.Message, r.DueAt, r.Status, r.SentAt); err != nil {
			return fmt.Errorf("reminders: %w", err)
		}
	}
	for _, n := range d.Notifications {
		if _, err := tx.Exec(`INSERT INTO notifications
			(id, user_id, kind, title, body, is_read, created_at) VALUES (?,?,?,?,?,?,?)`,
			n.ID, n.UserID, n.Kind, n.Title, n.Body, n.Read, n.CreatedAt); err != nil {
			return fmt.Errorf("notifications: %w", err)
		}
	}
	return nil
}

// ---------- helpers ----------

// orNull applique la règle unique des colonnes facultatives : la valeur zéro du
// type devient NULL (chaîne vide, 0 participant, poids ou hémoglobine inconnus).
// Un seul helper remplace les variantes par type.
func orNull[T comparable](v T) any {
	var zero T
	if v == zero {
		return nil
	}
	return v
}

func nullTimePtr(n sql.NullTime) *time.Time {
	if !n.Valid {
		return nil
	}
	t := n.Time.UTC()
	return &t
}

func strOf(n sql.NullString) string {
	if !n.Valid {
		return ""
	}
	return n.String
}

func stringList(raw string) []string {
	if raw == "" {
		return nil
	}
	var out []string
	if err := json.Unmarshal([]byte(raw), &out); err != nil {
		return nil
	}
	return out
}
