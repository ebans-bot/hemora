package server

import (
	"strings"
	"time"

	"hemora/server/internal/api"
	"hemora/server/internal/auth"
	"hemora/server/internal/geo"
	"hemora/server/internal/model"
	"hemora/server/internal/notify"
	"hemora/server/internal/protocol"
)

type idRequest struct {
	ID string `json:"id"`
}

func (c *conn) profileGet(env *protocol.Envelope) *protocol.Envelope {
	user, ok := c.srv.db.UserByID(c.user.ID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "compte introuvable")
	}
	res := api.ProfileResult{User: user, Subscriptions: c.srv.db.SubscriptionsOf(user.ID)}
	if user.Role == model.RoleClient {
		if p, ok := c.srv.db.DonorProfile(user.ID); ok {
			res.Donor = &p
		}
	}
	if h, ok := c.srv.db.HospitalOfStaff(user.ID); ok {
		res.Hospital = &h
	}
	if user.Role == model.RoleClient {
		res.Children = c.srv.db.ChildrenOf(user.ID)
	}
	res.Attestations = c.srv.db.AttestationsOf(user.ID)
	return protocol.NewResponse(env.ID, res)
}

func (c *conn) profileUpdate(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.ProfileUpdate](env)
	if errEnv != nil {
		return errEnv
	}
	user, ok := c.srv.db.UserByID(c.user.ID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "compte introuvable")
	}
	if name := trimSpace(req.FullName); name != "" {
		user.FullName = name
		if err := c.srv.db.UpdateUser(user); err != nil {
			return c.storeError(env.ID, err)
		}
	}
	if user.Role == model.RoleClient {
		profile, ok := c.srv.db.DonorProfile(user.ID)
		if !ok {
			profile = model.DonorProfile{UserID: user.ID, Available: true}
		}
		if req.BloodGroup != "" || req.Rh != "" {
			group, rh := req.BloodGroup, req.Rh
			if geo.Group(group, rh) == "" {
				return c.bad(env.ID, "groupe sanguin invalide (O, A, B, AB et rhésus + ou -)")
			}
			profile.BloodGroup, profile.Rh = group, rh
		}
		if req.City != "" {
			profile.City = req.City
		}
		if req.Lat != 0 || req.Lng != 0 {
			profile.Lat, profile.Lng = req.Lat, req.Lng
		}
		if req.BirthDate != nil {
			profile.BirthDate = req.BirthDate
		}
		if req.WeightKg > 0 {
			profile.WeightKg = req.WeightKg
		}
		if req.PreferredCenter != nil {
			profile.PreferredCenter = trimSpace(*req.PreferredCenter)
		}
		if _, err := c.srv.db.UpsertDonorProfile(profile); err != nil {
			return c.storeError(env.ID, err)
		}
	}
	c.user = user
	return c.profileGet(env)
}

func (c *conn) logout(env *protocol.Envelope) *protocol.Envelope {
	if c.token != "" {
		_ = c.srv.db.DeleteSession(c.token)
	}
	c.closeAfterWrite = true
	return protocol.NewResponse(env.ID, api.Empty{})
}

// ---------- hospitals & stock ----------

func (c *conn) hospitalList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.HospitalList](env)
	if errEnv != nil {
		return errEnv
	}
	items := c.srv.db.ListHospitals(req.ValidatedOnly)
	return protocol.NewResponse(env.ID, map[string]any{"hospitals": items})
}

func (c *conn) hospitalGet(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[idRequest](env)
	if errEnv != nil {
		return errEnv
	}
	h, ok := c.srv.db.Hospital(req.ID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "hôpital introuvable")
	}
	isStaff := false
	if own, ok := c.staffHospital(); ok && own.ID == h.ID {
		isStaff = true
		token, _ := c.srv.db.EnsureQR(h.ID)
		h.QRToken = token
	} else {
		h.QRToken = ""
	}
	return protocol.NewResponse(env.ID, api.HospitalResult{Hospital: h, Staff: isStaff})
}

func (c *conn) hospitalUpdate(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.HospitalUpdate](env)
	if errEnv != nil {
		return errEnv
	}
	if req.Description != "" {
		h.Description = req.Description
	}
	if req.Address != "" {
		h.Address = req.Address
	}
	if req.Phone != "" {
		h.Phone = req.Phone
	}
	if req.OpenHours != "" {
		h.OpenHours = req.OpenHours
	}
	if req.Specialties != nil {
		h.Specialties = req.Specialties
	}
	if req.Programs != nil {
		h.Programs = req.Programs
	}
	if req.Lat != 0 || req.Lng != 0 {
		h.Lat, h.Lng = req.Lat, req.Lng
	}
	if err := c.srv.db.UpdateHospital(h); err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"hospital": h})
}

func (c *conn) stockList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.StockList](env)
	if errEnv != nil {
		return errEnv
	}
	hospitalID := req.HospitalID
	if hospitalID == "" {
		if h, ok := c.staffHospital(); ok {
			hospitalID = h.ID
		}
	}
	items := c.srv.db.Stock(hospitalID)
	return protocol.NewResponse(env.ID, api.StockResult{Items: items})
}

// ---------- campaigns, quiz, trainings ----------

func (c *conn) campaignList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.CampaignList](env)
	if errEnv != nil {
		return errEnv
	}
	items := c.srv.db.ListCampaigns(req.HospitalID, req.Theme, req.Audience)
	return protocol.NewResponse(env.ID, map[string]any{"campaigns": items})
}

func (c *conn) campaignCreate(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.CampaignCreate](env)
	if errEnv != nil {
		return errEnv
	}
	if trimSpace(req.Title) == "" || trimSpace(req.Theme) == "" {
		return c.bad(env.ID, "titre et thème obligatoires")
	}
	if req.StartsAt.IsZero() {
		req.StartsAt = time.Now().UTC()
	}
	if req.EndsAt.IsZero() {
		req.EndsAt = req.StartsAt.Add(24 * time.Hour)
	}
	if req.EndsAt.Before(req.StartsAt) {
		return c.bad(env.ID, "la date de fin précède la date de début")
	}
	if len(req.Audience) == 0 {
		req.Audience = []string{"all"}
	}
	item, err := c.srv.db.CreateCampaign(model.Campaign{
		HospitalID: h.ID, Title: req.Title, Theme: req.Theme, Audience: req.Audience,
		Description: req.Description, Location: req.Location, StartsAt: req.StartsAt,
		EndsAt: req.EndsAt, FreeScreening: req.FreeScreening, ImageURL: req.ImageURL,
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"campaign": item})
}

func (c *conn) quizThemes(env *protocol.Envelope) *protocol.Envelope {
	return protocol.NewResponse(env.ID, map[string]any{"themes": c.srv.db.QuizThemes()})
}

func (c *conn) quizGet(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.QuizGet](env)
	if errEnv != nil {
		return errEnv
	}
	theme, ok := c.srv.db.QuizTheme(req.ThemeID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "thème introuvable")
	}
	return protocol.NewResponse(env.ID, api.QuizQuestionsResult{Theme: theme, Questions: c.srv.db.QuizQuestions(req.ThemeID)})
}

func (c *conn) quizSubmit(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.QuizSubmit](env)
	if errEnv != nil {
		return errEnv
	}
	if len(req.Answers) == 0 {
		return c.bad(env.ID, "aucune réponse fournie")
	}
	attempt, err := c.srv.db.SubmitQuiz(c.user.ID, req.ThemeID, req.Answers)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"attempt": attempt})
}

// quizThemeCreate publie un quiz pour les clients. C'est un acte hospitalier :
// le personnel du centre crée le contenu, la clé de correction reste au serveur.
func (c *conn) quizThemeCreate(env *protocol.Envelope) *protocol.Envelope {
	if _, errEnv := c.requireStaff(env); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.QuizThemeCreate](env)
	if errEnv != nil {
		return errEnv
	}
	title := trimSpace(req.Title)
	if title == "" {
		return c.bad(env.ID, "le titre du quiz est obligatoire")
	}
	if len(req.Questions) == 0 {
		return c.bad(env.ID, "ajoutez au moins une question")
	}
	questions := make([]model.QuizQuestion, 0, len(req.Questions))
	correct := make([]int, 0, len(req.Questions))
	for _, q := range req.Questions {
		prompt := trimSpace(q.Prompt)
		if prompt == "" {
			return c.bad(env.ID, "chaque question doit être formulée")
		}
		options := make([]model.QuizOption, 0, len(q.Options))
		for _, label := range q.Options {
			if label = trimSpace(label); label != "" {
				options = append(options, model.QuizOption{Label: label})
			}
		}
		if len(options) < 2 {
			return c.bad(env.ID, "chaque question demande au moins deux propositions")
		}
		if q.CorrectIndex < 0 || q.CorrectIndex >= len(options) {
			return c.bad(env.ID, "indiquez la bonne réponse de chaque question")
		}
		questions = append(questions, model.QuizQuestion{
			Prompt: prompt, Explanation: trimSpace(q.Explanation), Options: options,
		})
		correct = append(correct, q.CorrectIndex)
	}
	theme, err := c.srv.db.CreateQuizTheme(
		model.QuizTheme{Title: title, Description: trimSpace(req.Description)},
		questions, correct,
	)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"theme": theme})
}

func (c *conn) quizAttempts(env *protocol.Envelope) *protocol.Envelope {
	return protocol.NewResponse(env.ID, map[string]any{"attempts": c.srv.db.AttemptsOf(c.user.ID)})
}

func (c *conn) trainingList(env *protocol.Envelope) *protocol.Envelope {
	return protocol.NewResponse(env.ID, map[string]any{"trainings": c.srv.db.ListTrainings(c.user.ID)})
}

func (c *conn) trainingGet(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.TrainingGet](env)
	if errEnv != nil {
		return errEnv
	}
	t, ok := c.srv.db.Training(req.ID, c.user.ID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "formation introuvable")
	}
	return protocol.NewResponse(env.ID, map[string]any{"training": t})
}

func (c *conn) trainingComplete(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.TrainingComplete](env)
	if errEnv != nil {
		return errEnv
	}
	att, err := c.srv.db.CompleteTraining(c.user.ID, req.ID)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"attestation": att})
}

// trainingCreate publie une formation et ses leçons pour les clients.
func (c *conn) trainingCreate(env *protocol.Envelope) *protocol.Envelope {
	if _, errEnv := c.requireStaff(env); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.TrainingCreate](env)
	if errEnv != nil {
		return errEnv
	}
	title := trimSpace(req.Title)
	if title == "" {
		return c.bad(env.ID, "le titre de la formation est obligatoire")
	}
	lessons := make([]model.Lesson, 0, len(req.Lessons))
	for _, l := range req.Lessons {
		lessonTitle := trimSpace(l.Title)
		body := strings.TrimSpace(l.Body)
		if lessonTitle == "" || body == "" {
			return c.bad(env.ID, "chaque leçon demande un titre et un contenu")
		}
		lessons = append(lessons, model.Lesson{
			Title: lessonTitle, Body: body, ImageURL: trimSpace(l.ImageURL),
		})
	}
	if len(lessons) == 0 {
		return c.bad(env.ID, "ajoutez au moins une leçon")
	}
	training, err := c.srv.db.CreateTraining(model.Training{
		Title: title, Theme: trimSpace(req.Theme),
		Description: trimSpace(req.Description), Published: true, Lessons: lessons,
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"training": training})
}

func (c *conn) attestationList(env *protocol.Envelope) *protocol.Envelope {
	return protocol.NewResponse(env.ID, map[string]any{"attestations": c.srv.db.AttestationsOf(c.user.ID)})
}

func (c *conn) epidemicList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.EpidemicList](env)
	if errEnv != nil {
		return errEnv
	}
	status := req.Status
	if c.user.Role != model.RoleHospital {
		status = "published"
	}
	return protocol.NewResponse(env.ID, api.EpidemicResult{Alerts: c.srv.db.ListEpidemics(status, req.Zone)})
}

func (c *conn) epidemicValidate(env *protocol.Envelope) *protocol.Envelope {
	if _, errEnv := c.requireStaff(env); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.EpidemicValidate](env)
	if errEnv != nil {
		return errEnv
	}
	alert, err := c.srv.db.ValidateEpidemic(req.ID, c.user.ID, req.Publish)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	if req.Publish {
		c.srv.engine.PublishEpidemic(alert)
	}
	return protocol.NewResponse(env.ID, map[string]any{"alert": alert})
}

// ---------- notifications ----------

func (c *conn) notificationList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.NotificationList](env)
	if errEnv != nil {
		return errEnv
	}
	items := c.srv.db.ListNotifications(c.user.ID, req.UnreadOnly)
	return protocol.NewResponse(env.ID, map[string]any{"notifications": items})
}

func (c *conn) notificationRead(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.NotificationRead](env)
	if errEnv != nil {
		return errEnv
	}
	if err := c.srv.db.MarkNotificationRead(c.user.ID, req.ID); err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.Empty{})
}

// ---------- staff tooling ----------

func (c *conn) accountValidate(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.AccountValidation](env)
	if errEnv != nil {
		return errEnv
	}
	u, ok := c.srv.db.UserByPhone(auth.NormalisePhone(req.Phone))
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "aucun compte avec ce numéro")
	}
	if !req.Active {
		u.Status = model.StatusRejected
		if err := c.srv.db.UpdateUser(u); err != nil {
			return c.storeError(env.ID, err)
		}
		return protocol.NewResponse(env.ID, api.AccountValidationResult{User: u})
	}
	u.Status = model.StatusActive
	if u.Role == model.RoleHospital {
		position := req.Position
		if position == "" {
			position = "Personnel de santé"
		}
		if err := c.srv.db.ActivateStaff(u, h.ID, position); err != nil {
			return c.storeError(env.ID, err)
		}
		if fresh, ok := c.srv.db.UserByID(u.ID); ok {
			u = fresh
		}
		return protocol.NewResponse(env.ID, api.AccountValidationResult{User: u})
	}
	if err := c.srv.db.UpdateUser(u); err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.AccountValidationResult{User: u})
}

func (c *conn) devOutbox(env *protocol.Envelope) *protocol.Envelope {
	if !c.srv.cfg.DevMode {
		return protocol.NewError(env.ID, protocol.CodeForbidden, "réservé au mode démonstration")
	}
	req, errEnv := decode[api.DevOutbox](env)
	if errEnv != nil {
		return errEnv
	}
	ch, ok := c.srv.channel.(*notify.DevChannel)
	if !ok {
		return protocol.NewResponse(env.ID, api.DevOutboxResult{Stats: c.srv.db.Stats(), Online: c.srv.hub.Count()})
	}
	limit := req.Limit
	if limit <= 0 || limit > 200 {
		limit = 50
	}
	msgs := ch.Outbox()
	if len(msgs) > limit {
		msgs = msgs[:limit]
	}
	return protocol.NewResponse(env.ID, api.DevOutboxResult{Messages: msgs, Stats: c.srv.db.Stats(), Online: c.srv.hub.Count()})
}

// small local helpers
func trimSpace(s string) string { return strings.TrimSpace(s) }
