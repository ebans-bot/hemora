package store

import (
	"database/sql"
	"fmt"
	"time"

	"hemora/server/internal/model"
)

// load lit toutes les tables MySQL dans le modèle mémoire. Elle est appelée une
// seule fois, à l'ouverture, avant que le serveur n'accepte des connexions.
func (db *DB) load() error {
	if err := db.loadUsers(); err != nil {
		return err
	}
	if err := db.loadSessions(); err != nil {
		return err
	}
	if err := db.loadHospitals(); err != nil {
		return err
	}
	if err := db.loadDonors(); err != nil {
		return err
	}
	if err := db.loadStaff(); err != nil {
		return err
	}
	if err := db.loadQRCodes(); err != nil {
		return err
	}
	if err := db.loadStock(); err != nil {
		return err
	}
	if err := db.loadSubscriptions(); err != nil {
		return err
	}
	if err := db.loadProposals(); err != nil {
		return err
	}
	if err := db.loadRequests(); err != nil {
		return err
	}
	if err := db.loadOffers(); err != nil {
		return err
	}
	if err := db.loadAppointments(); err != nil {
		return err
	}
	if err := db.loadDonations(); err != nil {
		return err
	}
	if err := db.loadResults(); err != nil {
		return err
	}
	if err := db.loadCampaigns(); err != nil {
		return err
	}
	if err := db.loadQuiz(); err != nil {
		return err
	}
	if err := db.loadTrainings(); err != nil {
		return err
	}
	if err := db.loadAttestations(); err != nil {
		return err
	}
	if err := db.loadEpidemics(); err != nil {
		return err
	}
	if err := db.loadChildren(); err != nil {
		return err
	}
	if err := db.loadVaccinations(); err != nil {
		return err
	}
	if err := db.loadReminders(); err != nil {
		return err
	}
	if err := db.loadNotifications(); err != nil {
		return err
	}
	db.fillDerived()
	return nil
}

func (db *DB) loadUsers() error {
	rows, err := db.sqlDB.Query("SELECT id, phone, role, full_name, status, created_at FROM users")
	if err != nil {
		return fmt.Errorf("lecture users: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var u model.User
		if err := rows.Scan(&u.ID, &u.Phone, &u.Role, &u.FullName, &u.Status, &u.CreatedAt); err != nil {
			return err
		}
		u.CreatedAt = u.CreatedAt.UTC()
		db.Data.Users[u.ID] = u
		db.Data.UsersByPhone[u.Phone] = u.ID
	}
	return rows.Err()
}

func (db *DB) loadSessions() error {
	rows, err := db.sqlDB.Query("SELECT token, user_id, created_at, expires_at FROM sessions")
	if err != nil {
		return fmt.Errorf("lecture sessions: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var s model.Session
		if err := rows.Scan(&s.Token, &s.UserID, &s.CreatedAt, &s.ExpiresAt); err != nil {
			return err
		}
		s.CreatedAt, s.ExpiresAt = s.CreatedAt.UTC(), s.ExpiresAt.UTC()
		db.Data.Sessions[s.Token] = s
	}
	return rows.Err()
}

func (db *DB) loadHospitals() error {
	rows, err := db.sqlDB.Query(`SELECT id, name, city, address, phone, lat, lng, description,
		specialties, programs, open_hours, validated FROM hospitals`)
	if err != nil {
		return fmt.Errorf("lecture hospitals: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var h model.Hospital
		var spec, prog sql.NullString
		if err := rows.Scan(&h.ID, &h.Name, &h.City, &h.Address, &h.Phone, &h.Lat, &h.Lng,
			&h.Description, &spec, &prog, &h.OpenHours, &h.Validated); err != nil {
			return err
		}
		h.Specialties = stringList(strOf(spec))
		h.Programs = stringList(strOf(prog))
		db.Data.Hospitals[h.ID] = h
	}
	return rows.Err()
}

func (db *DB) loadDonors() error {
	rows, err := db.sqlDB.Query(`SELECT user_id, blood_group, rh, birth_date, weight_kg, city, lat, lng,
		available, last_donation_at, eligible_at, analyses_locked, analyses_hash,
		total_donations, validated_by_qr, preferred_center FROM donor_profiles`)
	if err != nil {
		return fmt.Errorf("lecture donor_profiles: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var p model.DonorProfile
		var birth, last, eligible sql.NullTime
		var weight sql.NullFloat64
		var city, hash, center sql.NullString
		if err := rows.Scan(&p.UserID, &p.BloodGroup, &p.Rh, &birth, &weight, &city, &p.Lat, &p.Lng,
			&p.Available, &last, &eligible, &p.AnalysesLocked, &hash,
			&p.TotalDonations, &p.ValidatedByQR, &center); err != nil {
			return err
		}
		p.BirthDate, p.LastDonationAt, p.EligibleAt = nullTimePtr(birth), nullTimePtr(last), nullTimePtr(eligible)
		if weight.Valid {
			p.WeightKg = weight.Float64
		}
		p.City, p.AnalysesHash = strOf(city), strOf(hash)
		p.PreferredCenter = strOf(center)
		db.Data.Donors[p.UserID] = p
	}
	return rows.Err()
}

func (db *DB) loadStaff() error {
	rows, err := db.sqlDB.Query("SELECT user_id, hospital_id, position FROM hospital_staff")
	if err != nil {
		return fmt.Errorf("lecture hospital_staff: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var s model.HospitalStaff
		if err := rows.Scan(&s.UserID, &s.HospitalID, &s.Position); err != nil {
			return err
		}
		db.Data.Staff[s.UserID] = s
	}
	return rows.Err()
}

func (db *DB) loadQRCodes() error {
	rows, err := db.sqlDB.Query("SELECT token, hospital_id FROM hospital_qr_codes WHERE revoked_at IS NULL")
	if err != nil {
		return fmt.Errorf("lecture hospital_qr_codes: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var token, hospitalID string
		if err := rows.Scan(&token, &hospitalID); err != nil {
			return err
		}
		db.Data.QRCodes[token] = hospitalID
	}
	if err := rows.Err(); err != nil {
		return err
	}
	db.Data.QRSequence = len(db.Data.QRCodes)
	return nil
}

func (db *DB) loadStock() error {
	rows, err := db.sqlDB.Query("SELECT hospital_id, blood_group, rh, units, updated_at FROM blood_stock")
	if err != nil {
		return fmt.Errorf("lecture blood_stock: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var item model.StockItem
		if err := rows.Scan(&item.HospitalID, &item.BloodGroup, &item.Rh, &item.Units, &item.UpdatedAt); err != nil {
			return err
		}
		item.UpdatedAt = item.UpdatedAt.UTC()
		item.LowLevel = item.Units <= 3
		db.Data.Stock[StockKey(item.HospitalID, item.BloodGroup, item.Rh)] = item
	}
	return rows.Err()
}

func (db *DB) loadSubscriptions() error {
	rows, err := db.sqlDB.Query("SELECT id, user_id, hospital_id, created_at FROM subscriptions")
	if err != nil {
		return fmt.Errorf("lecture subscriptions: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var s model.Subscription
		if err := rows.Scan(&s.ID, &s.UserID, &s.HospitalID, &s.CreatedAt); err != nil {
			return err
		}
		s.CreatedAt = s.CreatedAt.UTC()
		db.Data.Subs[s.ID] = s
	}
	return rows.Err()
}

func (db *DB) loadProposals() error {
	rows, err := db.sqlDB.Query(`SELECT id, client_id, hospital_id, kind, status, blood_group, rh,
		preferred_at, slot_hint, zone, participants, message, decision_note, decided_by, decided_at,
		appointment_id, campaign_id, created_at FROM proposals`)
	if err != nil {
		return fmt.Errorf("lecture proposals: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var p model.Proposal
		var group, rh, slot, zone, msg, note, decidedBy, aptID, cmpID sql.NullString
		var preferred, decidedAt sql.NullTime
		var participants sql.NullInt64
		if err := rows.Scan(&p.ID, &p.ClientID, &p.HospitalID, &p.Kind, &p.Status, &group, &rh,
			&preferred, &slot, &zone, &participants, &msg, &note, &decidedBy, &decidedAt,
			&aptID, &cmpID, &p.CreatedAt); err != nil {
			return err
		}
		p.BloodGroup, p.Rh = strOf(group), strOf(rh)
		p.PreferredAt, p.DecidedAt = nullTimePtr(preferred), nullTimePtr(decidedAt)
		p.SlotHint, p.Zone, p.Message = strOf(slot), strOf(zone), strOf(msg)
		p.DecisionNote, p.DecidedBy = strOf(note), strOf(decidedBy)
		p.AppointmentID, p.CampaignID = strOf(aptID), strOf(cmpID)
		if participants.Valid {
			p.Participants = int(participants.Int64)
		}
		p.CreatedAt = p.CreatedAt.UTC()
		db.Data.Proposals[p.ID] = p
	}
	return rows.Err()
}

func (db *DB) loadRequests() error {
	rows, err := db.sqlDB.Query(`SELECT id, hospital_id, created_by, blood_group, rh, units, urgency,
		status, note, radius_km, tier, accepted, patient_id, patient_name, created_at, updated_at, closed_at
		FROM blood_requests`)
	if err != nil {
		return fmt.Errorf("lecture blood_requests: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var r model.BloodRequest
		var closed sql.NullTime
		var patientID sql.NullString
		if err := rows.Scan(&r.ID, &r.HospitalID, &r.CreatedBy, &r.BloodGroup, &r.Rh, &r.Units,
			&r.Urgency, &r.Status, &r.Note, &r.RadiusKm, &r.Tier, &r.Accepted, &patientID, &r.PatientName,
			&r.CreatedAt, &r.UpdatedAt, &closed); err != nil {
			return err
		}
		r.ClosedAt = nullTimePtr(closed)
		r.PatientID = strOf(patientID)
		r.CreatedAt, r.UpdatedAt = r.CreatedAt.UTC(), r.UpdatedAt.UTC()
		db.Data.Requests[r.ID] = r
	}
	return rows.Err()
}

func (db *DB) loadOffers() error {
	rows, err := db.sqlDB.Query(`SELECT id, request_id, donor_id, tier, radius_km, channel, status,
		sent_at, reminded_at, responded_at FROM alert_offers`)
	if err != nil {
		return fmt.Errorf("lecture alert_offers: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var o model.AlertOffer
		var reminded, responded sql.NullTime
		if err := rows.Scan(&o.ID, &o.RequestID, &o.DonorID, &o.Tier, &o.RadiusKm, &o.Channel,
			&o.Status, &o.SentAt, &reminded, &responded); err != nil {
			return err
		}
		o.RemindedAt, o.RespondAt = nullTimePtr(reminded), nullTimePtr(responded)
		o.SentAt = o.SentAt.UTC()
		db.Data.Offers[o.ID] = o
	}
	return rows.Err()
}

func (db *DB) loadAppointments() error {
	rows, err := db.sqlDB.Query(`SELECT id, donor_id, hospital_id, scheduled_at, status,
		early_warning, note, proposal_id, created_at FROM appointments`)
	if err != nil {
		return fmt.Errorf("lecture appointments: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var a model.Appointment
		var note, proposal sql.NullString
		if err := rows.Scan(&a.ID, &a.DonorID, &a.HospitalID, &a.ScheduledAt, &a.Status,
			&a.EarlyWarning, &note, &proposal, &a.CreatedAt); err != nil {
			return err
		}
		a.Note, a.ProposalID = strOf(note), strOf(proposal)
		a.ScheduledAt, a.CreatedAt = a.ScheduledAt.UTC(), a.CreatedAt.UTC()
		db.Data.Appointments[a.ID] = a
	}
	return rows.Err()
}

func (db *DB) loadDonations() error {
	rows, err := db.sqlDB.Query(`SELECT id, donor_id, hospital_id, donated_at, blood_group, rh,
		appointment_id, status FROM donations`)
	if err != nil {
		return fmt.Errorf("lecture donations: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var d model.Donation
		var appointment sql.NullString
		if err := rows.Scan(&d.ID, &d.DonorID, &d.HospitalID, &d.DonatedAt, &d.BloodGroup, &d.Rh,
			&appointment, &d.Status); err != nil {
			return err
		}
		d.Appointment = strOf(appointment)
		d.DonatedAt = d.DonatedAt.UTC()
		db.Data.Donations[d.ID] = d
	}
	return rows.Err()
}

func (db *DB) loadResults() error {
	rows, err := db.sqlDB.Query(`SELECT id, donation_id, donor_id, hospital_id, hiv, hepatitis_b,
		hepatitis_c, syphilis, malaria, hemoglobin, notes, created_at FROM test_results`)
	if err != nil {
		return fmt.Errorf("lecture test_results: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var r model.TestResult
		var hb sql.NullFloat64
		if err := rows.Scan(&r.ID, &r.DonationID, &r.DonorID, &r.HospitalID, &r.HIV, &r.HepatitisB,
			&r.HepatitisC, &r.Syphilis, &r.Malaria, &hb, &r.Notes, &r.CreatedAt); err != nil {
			return err
		}
		if hb.Valid {
			r.Hemoglobin = hb.Float64
		}
		r.CreatedAt = r.CreatedAt.UTC()
		db.Data.Results[r.ID] = r
	}
	return rows.Err()
}

func (db *DB) loadCampaigns() error {
	rows, err := db.sqlDB.Query(`SELECT id, hospital_id, title, theme, audience, description, location,
		starts_at, ends_at, free_screening, image_url, proposal_id, created_at FROM campaigns`)
	if err != nil {
		return fmt.Errorf("lecture campaigns: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var c model.Campaign
		var audience, image, proposal sql.NullString
		if err := rows.Scan(&c.ID, &c.HospitalID, &c.Title, &c.Theme, &audience, &c.Description,
			&c.Location, &c.StartsAt, &c.EndsAt, &c.FreeScreening, &image, &proposal,
			&c.CreatedAt); err != nil {
			return err
		}
		c.Audience = stringList(strOf(audience))
		c.ImageURL, c.ProposalID = strOf(image), strOf(proposal)
		c.StartsAt, c.EndsAt = c.StartsAt.UTC(), c.EndsAt.UTC()
		c.CreatedAt = c.CreatedAt.UTC()
		db.Data.Campaigns[c.ID] = c
	}
	return rows.Err()
}

func (db *DB) loadQuiz() error {
	rows, err := db.sqlDB.Query("SELECT id, title, description FROM quiz_themes")
	if err != nil {
		return fmt.Errorf("lecture quiz_themes: %w", err)
	}
	for rows.Next() {
		var t model.QuizTheme
		if err := rows.Scan(&t.ID, &t.Title, &t.Description); err != nil {
			rows.Close()
			return err
		}
		db.Data.QuizThemes[t.ID] = t
	}
	rows.Close()

	qRows, err := db.sqlDB.Query("SELECT id, theme_id, prompt, explanation, position FROM quiz_questions")
	if err != nil {
		return fmt.Errorf("lecture quiz_questions: %w", err)
	}
	for qRows.Next() {
		var q model.QuizQuestion
		if err := qRows.Scan(&q.ID, &q.ThemeID, &q.Prompt, &q.Explanation, &q.Position); err != nil {
			qRows.Close()
			return err
		}
		db.Data.QuizQuestions[q.ID] = q
	}
	qRows.Close()

	oRows, err := db.sqlDB.Query("SELECT id, question_id, label, position, is_correct FROM quiz_options")
	if err != nil {
		return fmt.Errorf("lecture quiz_options: %w", err)
	}
	for oRows.Next() {
		var o model.QuizOption
		var correct bool
		if err := oRows.Scan(&o.ID, &o.QuestionID, &o.Label, &o.Position, &correct); err != nil {
			oRows.Close()
			return err
		}
		q := db.Data.QuizQuestions[o.QuestionID]
		q.Options = append(q.Options, o)
		db.Data.QuizQuestions[o.QuestionID] = q
		if correct {
			db.Data.QuizCorrect[o.QuestionID] = o.ID
		}
	}
	oRows.Close()

	aRows, err := db.sqlDB.Query(`SELECT id, user_id, theme_id, score, total, passed, created_at
		FROM quiz_attempts`)
	if err != nil {
		return fmt.Errorf("lecture quiz_attempts: %w", err)
	}
	for aRows.Next() {
		var a model.QuizAttempt
		if err := aRows.Scan(&a.ID, &a.UserID, &a.ThemeID, &a.Score, &a.Total, &a.Passed,
			&a.CreatedAt); err != nil {
			aRows.Close()
			return err
		}
		a.CreatedAt = a.CreatedAt.UTC()
		db.Data.QuizAttempts[a.ID] = a
	}
	aRows.Close()

	lRows, err := db.sqlDB.Query(`SELECT attempt_id, question_id, your_option_id, correct
		FROM quiz_attempt_lines`)
	if err != nil {
		return fmt.Errorf("lecture quiz_attempt_lines: %w", err)
	}
	defer lRows.Close()
	for lRows.Next() {
		var attemptID, questionID string
		var yourOption sql.NullString
		var correct bool
		if err := lRows.Scan(&attemptID, &questionID, &yourOption, &correct); err != nil {
			return err
		}
		a := db.Data.QuizAttempts[attemptID]
		line := model.QuizResultLine{
			QuestionID: questionID, Correct: correct, YourOption: strOf(yourOption),
			CorrectOption: db.Data.QuizCorrect[questionID],
		}
		if q, ok := db.Data.QuizQuestions[questionID]; ok {
			line.Explanation = q.Explanation
		}
		a.Lines = append(a.Lines, line)
		db.Data.QuizAttempts[attemptID] = a
	}
	return lRows.Err()
}

func (db *DB) loadTrainings() error {
	rows, err := db.sqlDB.Query("SELECT id, title, theme, description, published FROM trainings")
	if err != nil {
		return fmt.Errorf("lecture trainings: %w", err)
	}
	for rows.Next() {
		var t model.Training
		if err := rows.Scan(&t.ID, &t.Title, &t.Theme, &t.Description, &t.Published); err != nil {
			rows.Close()
			return err
		}
		db.Data.Trainings[t.ID] = t
	}
	rows.Close()

	lRows, err := db.sqlDB.Query("SELECT id, training_id, title, body, image_url, position FROM lessons")
	if err != nil {
		return fmt.Errorf("lecture lessons: %w", err)
	}
	defer lRows.Close()
	for lRows.Next() {
		var l model.Lesson
		var image sql.NullString
		if err := lRows.Scan(&l.ID, &l.TrainingID, &l.Title, &l.Body, &image, &l.Position); err != nil {
			return err
		}
		l.ImageURL = strOf(image)
		db.Data.Lessons[l.ID] = l
	}
	return lRows.Err()
}

func (db *DB) loadAttestations() error {
	rows, err := db.sqlDB.Query(`SELECT id, user_id, training_id, reference, issued_at FROM attestations`)
	if err != nil {
		return fmt.Errorf("lecture attestations: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var a model.Attestation
		if err := rows.Scan(&a.ID, &a.UserID, &a.TrainingID, &a.Reference, &a.IssuedAt); err != nil {
			return err
		}
		a.IssuedAt = a.IssuedAt.UTC()
		db.Data.Attestations[a.ID] = a
	}
	return rows.Err()
}

func (db *DB) loadEpidemics() error {
	rows, err := db.sqlDB.Query(`SELECT id, disease, zone, level, title, body, image_url,
		source_name, source_url, status, published_at, validated_by, created_at FROM epidemic_alerts`)
	if err != nil {
		return fmt.Errorf("lecture epidemic_alerts: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var e model.EpidemicAlert
		var image, validatedBy sql.NullString
		var published sql.NullTime
		if err := rows.Scan(&e.ID, &e.Disease, &e.Zone, &e.Level, &e.Title, &e.Body, &image,
			&e.SourceName, &e.SourceURL, &e.Status, &published, &validatedBy, &e.CreatedAt); err != nil {
			return err
		}
		e.ImageURL, e.ValidatedBy = strOf(image), strOf(validatedBy)
		e.PublishedAt = nullTimePtr(published)
		e.CreatedAt = e.CreatedAt.UTC()
		db.Data.Epidemics[e.ID] = e
	}
	return rows.Err()
}

func (db *DB) loadChildren() error {
	rows, err := db.sqlDB.Query("SELECT id, guardian_id, full_name, birth_date, sex, created_at FROM children")
	if err != nil {
		return fmt.Errorf("lecture children: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var c model.Child
		if err := rows.Scan(&c.ID, &c.GuardianID, &c.FullName, &c.BirthDate, &c.Sex, &c.CreatedAt); err != nil {
			return err
		}
		c.BirthDate, c.CreatedAt = c.BirthDate.UTC(), c.CreatedAt.UTC()
		db.Data.Children[c.ID] = c
	}
	return rows.Err()
}

func (db *DB) loadVaccinations() error {
	rows, err := db.sqlDB.Query(`SELECT id, child_id, hospital_id, vaccine, dose_number,
		administered_at, next_due_at, notes FROM vaccinations`)
	if err != nil {
		return fmt.Errorf("lecture vaccinations: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var v model.Vaccination
		var due sql.NullTime
		if err := rows.Scan(&v.ID, &v.ChildID, &v.HospitalID, &v.Vaccine, &v.DoseNumber,
			&v.AdministeredAt, &due, &v.Notes); err != nil {
			return err
		}
		v.NextDueAt = nullTimePtr(due)
		v.AdministeredAt = v.AdministeredAt.UTC()
		db.Data.Vaccinations[v.ID] = v
	}
	return rows.Err()
}

func (db *DB) loadReminders() error {
	rows, err := db.sqlDB.Query(`SELECT id, user_id, child_id, kind, message, due_at, status, sent_at
		FROM reminders`)
	if err != nil {
		return fmt.Errorf("lecture reminders: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var r model.Reminder
		var child sql.NullString
		var sent sql.NullTime
		if err := rows.Scan(&r.ID, &r.UserID, &child, &r.Kind, &r.Message, &r.DueAt, &r.Status, &sent); err != nil {
			return err
		}
		r.ChildID = strOf(child)
		r.SentAt = nullTimePtr(sent)
		r.DueAt = r.DueAt.UTC()
		db.Data.Reminders[r.ID] = r
	}
	return rows.Err()
}

func (db *DB) loadNotifications() error {
	rows, err := db.sqlDB.Query(`SELECT id, user_id, kind, title, body, is_read, created_at
		FROM notifications`)
	if err != nil {
		return fmt.Errorf("lecture notifications: %w", err)
	}
	defer rows.Close()
	for rows.Next() {
		var n model.Notification
		if err := rows.Scan(&n.ID, &n.UserID, &n.Kind, &n.Title, &n.Body, &n.Read, &n.CreatedAt); err != nil {
			return err
		}
		n.CreatedAt = n.CreatedAt.UTC()
		db.Data.Notifications[n.ID] = n
	}
	return rows.Err()
}

// fillDerived recompute les champs d'affichage que le store renseigne d'habitude
// à la lecture (nom d'hôpital, nom du donneur...). Sans cela, l'application
// afficherait des libellés vides après un redémarrage.
func (db *DB) fillDerived() {
	for id, r := range db.Data.Requests {
		if h, ok := db.Data.Hospitals[r.HospitalID]; ok {
			r.Hospital = h.Name
			db.Data.Requests[id] = r
		}
	}
	for id, a := range db.Data.Appointments {
		if h, ok := db.Data.Hospitals[a.HospitalID]; ok {
			a.Hospital = h.Name
		}
		if u, ok := db.Data.Users[a.DonorID]; ok {
			a.DonorName = u.FullName
		}
		db.Data.Appointments[id] = a
	}
	for id, v := range db.Data.Vaccinations {
		if h, ok := db.Data.Hospitals[v.HospitalID]; ok {
			v.Hospital = h.Name
		}
		if c, ok := db.Data.Children[v.ChildID]; ok {
			v.ChildName = c.FullName
		}
		db.Data.Vaccinations[id] = v
	}
	for id, c := range db.Data.Campaigns {
		if h, ok := db.Data.Hospitals[c.HospitalID]; ok {
			c.Hospital = h.Name
			db.Data.Campaigns[id] = c
		}
	}
	for id, a := range db.Data.Attestations {
		if t, ok := db.Data.Trainings[a.TrainingID]; ok {
			a.Training = t.Title
			db.Data.Attestations[id] = a
		}
	}
	for id, s := range db.Data.Subs {
		if h, ok := db.Data.Hospitals[s.HospitalID]; ok {
			s.Hospital = h.Name
			db.Data.Subs[id] = s
		}
	}
	for id, item := range db.Data.Stock {
		if h, ok := db.Data.Hospitals[item.HospitalID]; ok {
			item.Hospital = h.Name
			db.Data.Stock[id] = item
		}
	}
	// Horodatage de référence du store, utilisé par certains affichages.
	db.Data.SavedAt = time.Now().UTC()
}
