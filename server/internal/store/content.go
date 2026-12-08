package store

import (
	"sort"
	"time"

	"hemora/server/internal/auth"
	"hemora/server/internal/model"
)

// ---------- campaigns ----------

// CreateCampaign publishes a screening or public-health campaign.
func (db *DB) CreateCampaign(c model.Campaign) (model.Campaign, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if c.ID == "" {
		c.ID = auth.NewID("cmp_")
	}
	if c.CreatedAt.IsZero() {
		c.CreatedAt = nowUTC()
	}
	if h, ok := db.Data.Hospitals[c.HospitalID]; ok {
		c.Hospital = h.Name
	}
	db.Data.Campaigns[c.ID] = c
	return c, db.saveLocked()
}

// ListCampaigns filters by hospital, theme and audience.
func (db *DB) ListCampaigns(hospitalID, theme, audience string) []model.Campaign {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Campaign, 0)
	for _, c := range db.Data.Campaigns {
		if hospitalID != "" && c.HospitalID != hospitalID {
			continue
		}
		if theme != "" && c.Theme != theme {
			continue
		}
		if audience != "" && !containsFold(c.Audience, audience) && !containsFold(c.Audience, "all") {
			continue
		}
		if h, ok := db.Data.Hospitals[c.HospitalID]; ok {
			c.Hospital = h.Name
		}
		out = append(out, c)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].StartsAt.Before(out[j].StartsAt) })
	return out
}

// ---------- quiz ----------

func (db *DB) QuizThemes() []model.QuizTheme {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := pickAll(db.Data.QuizThemes)
	sort.Slice(out, func(i, j int) bool { return out[i].Title < out[j].Title })
	return out
}

func (db *DB) QuizTheme(id string) (model.QuizTheme, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	t, ok := db.Data.QuizThemes[id]
	return t, ok
}

// QuizQuestions returns the questions with options, without the answer key.
func (db *DB) QuizQuestions(themeID string) []model.QuizQuestion {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.QuizQuestion, 0)
	for _, q := range db.Data.QuizQuestions {
		if q.ThemeID != themeID {
			continue
		}
		sorted := make([]model.QuizOption, len(q.Options))
		copy(sorted, q.Options)
		sort.Slice(sorted, func(i, j int) bool { return sorted[i].Position < sorted[j].Position })
		q.Options = sorted
		out = append(out, q)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Position < out[j].Position })
	return out
}

// QuizQuestion returns one question with its answer key (server side only).
func (db *DB) QuizQuestion(id string) (model.QuizQuestion, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	q, ok := db.Data.QuizQuestions[id]
	if !ok {
		return model.QuizQuestion{}, false
	}
	q.Options = append([]model.QuizOption(nil), q.Options...)
	return q, true
}

// CreateQuizTheme publishes a theme with its questions. Each question carries
// its options in display order and the index of the right one: the answer key
// is kept apart in QuizCorrect, so client payloads never contain it.
func (db *DB) CreateQuizTheme(theme model.QuizTheme, questions []model.QuizQuestion, correctIndexes []int) (model.QuizTheme, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	theme.ID = auth.NewID("qzt_")
	db.Data.QuizThemes[theme.ID] = theme
	for i := range questions {
		q := questions[i]
		q.ID = auth.NewID("qzq_")
		q.ThemeID = theme.ID
		q.Position = i + 1
		for j := range q.Options {
			q.Options[j].ID = auth.NewID("qzo_")
			q.Options[j].QuestionID = q.ID
			q.Options[j].Position = j + 1
			if j == correctIndexes[i] {
				db.Data.QuizCorrect[q.ID] = q.Options[j].ID
			}
		}
		db.Data.QuizQuestions[q.ID] = q
	}
	return theme, db.saveLocked()
}

// SubmitQuiz grades the answers and stores the attempt.
func (db *DB) SubmitQuiz(userID, themeID string, answers []model.QuizSubmission) (model.QuizAttempt, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	theme, ok := db.Data.QuizThemes[themeID]
	if !ok {
		return model.QuizAttempt{}, ErrNotFound
	}
	questions := make(map[string]model.QuizQuestion)
	for _, q := range db.Data.QuizQuestions {
		if q.ThemeID == themeID {
			questions[q.ID] = q
		}
	}
	if len(questions) == 0 {
		return model.QuizAttempt{}, ErrNotFound
	}
	lines := make([]model.QuizResultLine, 0, len(questions))
	score := 0
	for _, a := range answers {
		q, ok := questions[a.QuestionID]
		if !ok {
			continue
		}
		correct := db.Data.QuizCorrect[q.ID]
		good := a.OptionID == correct
		if good {
			score++
		}
		lines = append(lines, model.QuizResultLine{
			QuestionID:    q.ID,
			Correct:       good,
			CorrectOption: correct,
			YourOption:    a.OptionID,
			Explanation:   q.Explanation,
		})
	}
	total := len(questions)
	attempt := model.QuizAttempt{
		ID:        auth.NewID("qza_"),
		UserID:    userID,
		ThemeID:   themeID,
		Theme:     theme.Title,
		Score:     score,
		Total:     total,
		Passed:    total > 0 && float64(score)/float64(total) >= 0.7,
		Lines:     lines,
		CreatedAt: nowUTC(),
	}
	db.Data.QuizAttempts[attempt.ID] = attempt
	return attempt, db.saveLocked()
}

// AttemptsOf lists a user's quiz attempts, newest first.
func (db *DB) AttemptsOf(userID string) []model.QuizAttempt {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.QuizAttempt, 0)
	for _, a := range db.Data.QuizAttempts {
		if a.UserID != userID {
			continue
		}
		// Attempts are stored with their detailed lines; summaries are enough here.
		out = append(out, model.QuizAttempt{ID: a.ID, UserID: a.UserID, ThemeID: a.ThemeID, Theme: a.Theme, Score: a.Score, Total: a.Total, Passed: a.Passed, CreatedAt: a.CreatedAt})
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

// ---------- trainings ----------

// ListTrainings returns the published courses and whether the user finished them.
func (db *DB) ListTrainings(userID string) []model.Training {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Training, 0)
	for _, t := range db.Data.Trainings {
		if !t.Published {
			continue
		}
		t.Lessons = nil
		if userID != "" {
			for _, a := range db.Data.Attestations {
				if a.UserID == userID && a.TrainingID == t.ID {
					t.Completed = true
					break
				}
			}
		}
		out = append(out, t)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Title < out[j].Title })
	return out
}

// Training returns a course and its lessons (and completion for userID).
func (db *DB) Training(id, userID string) (model.Training, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	t, ok := db.Data.Trainings[id]
	if !ok {
		return model.Training{}, false
	}
	lessons := make([]model.Lesson, 0)
	for _, l := range db.Data.Lessons {
		if l.TrainingID == id {
			lessons = append(lessons, l)
		}
	}
	sort.Slice(lessons, func(i, j int) bool { return lessons[i].Position < lessons[j].Position })
	t.Lessons = lessons
	if userID != "" {
		for _, a := range db.Data.Attestations {
			if a.UserID == userID && a.TrainingID == t.ID {
				t.Completed = true
			}
		}
	}
	return t, true
}

// CreateTraining publishes a course and its lessons. Lessons live in their own
// map, positioned in the order the hospital entered them; the course itself is
// stored without them, as the seed does.
func (db *DB) CreateTraining(t model.Training) (model.Training, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	t.ID = auth.NewID("trn_")
	lessons := t.Lessons
	t.Lessons = nil
	db.Data.Trainings[t.ID] = t
	for i := range lessons {
		lessons[i].ID = auth.NewID("lsn_")
		lessons[i].TrainingID = t.ID
		lessons[i].Position = i + 1
		db.Data.Lessons[lessons[i].ID] = lessons[i]
	}
	return t, db.saveLocked()
}

// CompleteTraining issues an attestation once per user and course.
func (db *DB) CompleteTraining(userID, trainingID string) (model.Attestation, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	t, ok := db.Data.Trainings[trainingID]
	if !ok {
		return model.Attestation{}, ErrNotFound
	}
	for _, a := range db.Data.Attestations {
		if a.UserID == userID && a.TrainingID == trainingID {
			a.Training = t.Title
			return a, nil
		}
	}
	att := model.Attestation{
		ID:         auth.NewID("att_"),
		UserID:     userID,
		TrainingID: trainingID,
		Training:   t.Title,
		Reference:  auth.Reference("HEMORA"),
		IssuedAt:   nowUTC(),
	}
	db.Data.Attestations[att.ID] = att
	return att, db.saveLocked()
}

// AttestationsOf lists a user's certificates.
func (db *DB) AttestationsOf(userID string) []model.Attestation {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Attestation, 0)
	for _, a := range db.Data.Attestations {
		if a.UserID == userID {
			out = append(out, a)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].IssuedAt.After(out[j].IssuedAt) })
	return out
}

// ---------- epidemic alerts ----------

func (db *DB) CreateEpidemic(e model.EpidemicAlert) (model.EpidemicAlert, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if e.ID == "" {
		e.ID = auth.NewID("epi_")
	}
	if e.Status == "" {
		e.Status = "pending"
	}
	if e.CreatedAt.IsZero() {
		e.CreatedAt = nowUTC()
	}
	db.Data.Epidemics[e.ID] = e
	return e, db.saveLocked()
}

// ListEpidemics filters by status (pending, published, rejected) and zone.
func (db *DB) ListEpidemics(status, zone string) []model.EpidemicAlert {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.EpidemicAlert, 0)
	for _, e := range db.Data.Epidemics {
		if status != "" && e.Status != status {
			continue
		}
		if zone != "" && !containsFold([]string{e.Zone}, zone) {
			continue
		}
		out = append(out, e)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

// Epidemic returns one alert.
func (db *DB) Epidemic(id string) (model.EpidemicAlert, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	e, ok := db.Data.Epidemics[id]
	return e, ok
}

// ValidateEpidemic publishes or rejects a collected alert.
func (db *DB) ValidateEpidemic(id, staffID string, publish bool) (model.EpidemicAlert, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	e, ok := db.Data.Epidemics[id]
	if !ok {
		return model.EpidemicAlert{}, ErrNotFound
	}
	if e.Status != "pending" {
		return model.EpidemicAlert{}, ErrInvalidState
	}
	e.ValidatedBy = staffID
	if publish {
		e.Status = "published"
		at := nowUTC()
		e.PublishedAt = &at
	} else {
		e.Status = "rejected"
	}
	db.Data.Epidemics[id] = e
	return e, db.saveLocked()
}

// CheckZone returns the users who should receive an alert for a zone: everyone
// whose donor profile or child is registered in that city.
func (db *DB) UsersInZone(zone string) []string {
	db.mu.RLock()
	defer db.mu.RUnlock()
	seen := map[string]struct{}{}
	out := make([]string, 0)
	for id, p := range db.Data.Donors {
		if zone == "" || containsFold([]string{p.City}, zone) {
			if _, ok := seen[id]; !ok {
				seen[id] = struct{}{}
				out = append(out, id)
			}
		}
	}
	for _, s := range db.Data.Subs {
		if h, ok := db.Data.Hospitals[s.HospitalID]; ok && (zone == "" || containsFold([]string{h.City}, zone)) {
			if _, ok := seen[s.UserID]; !ok {
				seen[s.UserID] = struct{}{}
				out = append(out, s.UserID)
			}
		}
	}
	return out
}

// ---------- notifications ----------

// AddNotification stores and returns an in-app notification.
func (db *DB) AddNotification(n model.Notification) (model.Notification, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if n.ID == "" {
		n.ID = auth.NewID("ntf_")
	}
	if n.CreatedAt.IsZero() {
		n.CreatedAt = nowUTC()
	}
	db.Data.Notifications[n.ID] = n
	return n, db.saveLocked()
}

func (db *DB) ListNotifications(userID string, unreadOnly bool) []model.Notification {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Notification, 0)
	for _, n := range db.Data.Notifications {
		if n.UserID != userID {
			continue
		}
		if unreadOnly && n.Read {
			continue
		}
		out = append(out, n)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

func (db *DB) MarkNotificationRead(userID, id string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	n, ok := db.Data.Notifications[id]
	if !ok || n.UserID != userID {
		return ErrNotFound
	}
	n.Read = true
	db.Data.Notifications[id] = n
	return db.saveLocked()
}

// ---------- mother & child ----------

func (db *DB) CreateChild(c model.Child) (model.Child, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if c.ID == "" {
		c.ID = auth.NewID("chl_")
	}
	if c.CreatedAt.IsZero() {
		c.CreatedAt = nowUTC()
	}
	db.Data.Children[c.ID] = c
	return c, db.saveLocked()
}

// ChildrenOf lists the children of a guardian; guardians only see their own.
func (db *DB) ChildrenOf(guardianID string) []model.Child {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Child, 0)
	for _, c := range db.Data.Children {
		if c.GuardianID == guardianID {
			out = append(out, c)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].BirthDate.After(out[j].BirthDate) })
	return out
}

func (db *DB) Child(id string) (model.Child, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	c, ok := db.Data.Children[id]
	return c, ok
}

// AddVaccination records a dose given by a validated centre.
func (db *DB) AddVaccination(v model.Vaccination) (model.Vaccination, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if v.ID == "" {
		v.ID = auth.NewID("vac_")
	}
	if v.AdministeredAt.IsZero() {
		v.AdministeredAt = nowUTC()
	}
	if _, ok := db.Data.Children[v.ChildID]; !ok {
		return model.Vaccination{}, ErrNotFound
	}
	db.Data.Vaccinations[v.ID] = v
	if c, ok := db.Data.Children[v.ChildID]; ok {
		v.ChildName = c.FullName
	}
	if h, ok := db.Data.Hospitals[v.HospitalID]; ok {
		v.Hospital = h.Name
	}
	return v, db.saveLocked()
}

// VaccinationsOfChild returns the vaccination record of one child.
func (db *DB) VaccinationsOfChild(childID string) []model.Vaccination {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Vaccination, 0)
	for _, v := range db.Data.Vaccinations {
		if v.ChildID != childID {
			continue
		}
		if c, ok := db.Data.Children[v.ChildID]; ok {
			v.ChildName = c.FullName
		}
		if h, ok := db.Data.Hospitals[v.HospitalID]; ok {
			v.Hospital = h.Name
		}
		out = append(out, v)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].AdministeredAt.Before(out[j].AdministeredAt) })
	return out
}

// VaccinationsOfGuardian flattens the records of all the children of a parent.
func (db *DB) VaccinationsOfGuardian(guardianID string) []model.Vaccination {
	children := db.ChildrenOf(guardianID)
	out := make([]model.Vaccination, 0)
	for _, c := range children {
		out = append(out, db.VaccinationsOfChild(c.ID)...)
	}
	return out
}

func (db *DB) AddReminder(r model.Reminder) (model.Reminder, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if r.ID == "" {
		r.ID = auth.NewID("rem_")
	}
	if r.Status == "" {
		r.Status = "pending"
	}
	db.Data.Reminders[r.ID] = r
	return r, db.saveLocked()
}

func (db *DB) RemindersOf(userID string) []model.Reminder {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Reminder, 0)
	for _, r := range db.Data.Reminders {
		if r.UserID == userID {
			out = append(out, r)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].DueAt.Before(out[j].DueAt) })
	return out
}

// CompleteReminder marks a reminder as done.
func (db *DB) CompleteReminder(userID, id string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	r, ok := db.Data.Reminders[id]
	if !ok || r.UserID != userID {
		return ErrNotFound
	}
	r.Status = "done"
	db.Data.Reminders[id] = r
	return db.saveLocked()
}

// PendingRemindersBefore returns reminders due before t that were not sent.
func (db *DB) PendingRemindersBefore(t time.Time) []model.Reminder {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Reminder, 0)
	for _, r := range db.Data.Reminders {
		if r.Status == "pending" && !r.DueAt.After(t) {
			out = append(out, r)
		}
	}
	return out
}

// MarkReminderSent flags a reminder as notified.
func (db *DB) MarkReminderSent(id string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	r, ok := db.Data.Reminders[id]
	if !ok {
		return ErrNotFound
	}
	r.Status = "sent"
	at := nowUTC()
	r.SentAt = &at
	db.Data.Reminders[id] = r
	return db.saveLocked()
}
