package server

import (
	"sort"
	"time"

	"hemora/server/internal/api"
	"hemora/server/internal/geo"
	"hemora/server/internal/model"
	"hemora/server/internal/protocol"
)

const resultsWarning = "Ces résultats sont strictement confidentiels. En cas de résultat positif, un professionnel de santé est disponible pour vous accompagner : ne restez pas seul."

func (c *conn) donorAvailability(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.AvailabilityUpdate](env)
	if errEnv != nil {
		return errEnv
	}
	if err := c.srv.db.SetAvailability(c.user.ID, req.Available); err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"available": req.Available})
}

func (c *conn) donorLocation(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.LocationUpdate](env)
	if errEnv != nil {
		return errEnv
	}
	if req.Lat == 0 && req.Lng == 0 {
		return c.bad(env.ID, "position invalide")
	}
	if err := c.srv.db.SetDonorLocation(c.user.ID, req.Lat, req.Lng, req.City); err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.Empty{})
}

// ---------- alerts ----------

func (c *conn) alertList(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.AlertList](env)
	if errEnv != nil {
		return errEnv
	}
	donor, _ := c.srv.db.DonorProfile(c.user.ID)
	views := make([]api.OfferView, 0)
	for _, o := range c.srv.db.OffersOfDonor(c.user.ID, 50) {
		if req.OnlyPending && o.Status != "sent" {
			continue
		}
		if o.Status == "cancelled" || o.Status == "expired" {
			continue
		}
		r, ok := c.srv.db.Request(o.RequestID)
		if !ok {
			continue
		}
		h, _ := c.srv.db.Hospital(r.HospitalID)
		views = append(views, api.OfferView{
			Offer: o, Request: r, Hospital: h, Donor: &donor,
			DistanceKm: geo.DistanceKm(h.Lat, h.Lng, donor.Lat, donor.Lng),
		})
	}
	sort.Slice(views, func(i, j int) bool { return views[i].Offer.SentAt.After(views[j].Offer.SentAt) })
	return protocol.NewResponse(env.ID, map[string]any{"alerts": views})
}

func (c *conn) alertResponse(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.AlertResponse](env)
	if errEnv != nil {
		return errEnv
	}
	offer, request, err := c.srv.engine.Respond(req.OfferID, c.user.ID, req.Accept)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	msg := "Merci, votre réponse a été transmise à l'hôpital."
	if !req.Accept {
		msg = "Votre indisponibilité a été enregistrée. Merci d'avoir répondu."
	}
	return protocol.NewResponse(env.ID, api.AlertResponseResult{Offer: offer, Request: request, Message: msg})
}

// ---------- appointments ----------

func (c *conn) appointmentCreate(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.AppointmentCreate](env)
	if errEnv != nil {
		return errEnv
	}
	if req.HospitalID == "" {
		return c.bad(env.ID, "choisissez un centre")
	}
	if _, ok := c.srv.db.Hospital(req.HospitalID); !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "hôpital introuvable")
	}
	if req.ScheduledAt.IsZero() || req.ScheduledAt.Before(time.Now().Add(-5*time.Minute)) {
		return c.bad(env.ID, "la date du rendez-vous doit être dans le futur")
	}
	appointment, err := c.srv.db.CreateAppointment(model.Appointment{
		DonorID: c.user.ID, HospitalID: req.HospitalID, ScheduledAt: req.ScheduledAt.UTC(),
		Note: trimSpace(req.Note),
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	res := api.AppointmentResult{Appointment: appointment, EarlyWarning: appointment.EarlyWarning}
	if appointment.EarlyWarning {
		res.Message = "Attention : ce créneau est plus tôt que la date d'éligibilité conseillée. L'hôpital décidera le jour du don."
	}
	return protocol.NewResponse(env.ID, res)
}

func (c *conn) appointmentList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.AppointmentList](env)
	if errEnv != nil {
		return errEnv
	}
	var items []model.Appointment
	switch req.Scope {
	case "hospital":
		h, errEnv := c.requireStaff(env)
		if errEnv != nil {
			return errEnv
		}
		items = c.srv.db.ListAppointments("", h.ID)
	case "mine", "":
		items = c.srv.db.ListAppointments(c.user.ID, "")
	default:
		return c.bad(env.ID, "portée inconnue")
	}
	return protocol.NewResponse(env.ID, map[string]any{"appointments": items})
}

func (c *conn) appointmentStatus(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.AppointmentStatus](env)
	if errEnv != nil {
		return errEnv
	}
	a, ok := c.srv.db.Appointment(req.ID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "rendez-vous introuvable")
	}
	allowed := false
	switch c.user.Role {
	case model.RoleClient:
		allowed = a.DonorID == c.user.ID && req.Status == "cancelled"
	case model.RoleHospital:
		h, ok := c.staffHospital()
		allowed = ok && h.ID == a.HospitalID && (req.Status == "checked_in" || req.Status == "done" || req.Status == "no_show")
	}
	if !allowed {
		return c.forbid(env.ID, "action non autorisée sur ce rendez-vous")
	}
	updated, err := c.srv.db.SetAppointmentStatus(req.ID, req.Status)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	if req.Status == "checked_in" || req.Status == "done" || req.Status == "cancelled" {
		n, _ := c.srv.db.AddNotification(model.Notification{
			UserID: a.DonorID, Kind: "appointment", Title: "Rendez-vous mis à jour",
			Body: "Statut : " + req.Status,
		})
		c.srv.hub.SendUser(a.DonorID, protocol.NewEvent("notification", api.EventNotification{Notification: n}))
	}
	return protocol.NewResponse(env.ID, map[string]any{"appointment": updated})
}

// ---------- analyses ----------

func (c *conn) analysesLock(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.AnalysesPassword](env)
	if errEnv != nil {
		return errEnv
	}
	if err := c.srv.db.SetAnalysesPassword(c.user.ID, req.Password); err != nil {
		return c.bad(env.ID, err.Error())
	}
	return protocol.NewResponse(env.ID, map[string]any{"locked": true})
}

func (c *conn) analysesUnlock(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.AnalysesPassword](env)
	if errEnv != nil {
		return errEnv
	}
	if !c.srv.db.CheckAnalysesPassword(c.user.ID, req.Password) {
		return protocol.NewError(env.ID, protocol.CodeForbidden, "mot de passe incorrect")
	}
	results := c.srv.db.TestResultsOf(c.user.ID)
	if results == nil {
		results = []model.TestResult{}
	}
	return protocol.NewResponse(env.ID, api.ResultsResult{Locked: true, Unlocked: true, Warning: resultsWarning, Results: results})
}

func (c *conn) resultsGet(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.ResultsGet](env)
	if errEnv != nil {
		return errEnv
	}
	profile, _ := c.srv.db.DonorProfile(c.user.ID)
	if profile.AnalysesLocked {
		if req.Password == "" {
			return protocol.NewResponse(env.ID, api.ResultsResult{Locked: true, Results: []model.TestResult{}})
		}
		if !c.srv.db.CheckAnalysesPassword(c.user.ID, req.Password) {
			return protocol.NewError(env.ID, protocol.CodeForbidden, "mot de passe incorrect")
		}
	}
	results := c.srv.db.TestResultsOf(c.user.ID)
	if results == nil {
		results = []model.TestResult{}
	}
	return protocol.NewResponse(env.ID, api.ResultsResult{Locked: profile.AnalysesLocked, Unlocked: true, Warning: resultsWarning, Results: results})
}

// ---------- subscriptions ----------

func (c *conn) subscriptionQR(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.QRSubscribe](env)
	if errEnv != nil {
		return errEnv
	}
	h, ok := c.srv.db.HospitalByQR(trimSpace(req.Token))
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "code QR inconnu ou expiré")
	}
	sub, err := c.srv.db.Subscribe(c.user.ID, h.ID)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.SubscriptionResult{Subscription: sub, Hospital: h})
}

func (c *conn) subscriptionList(env *protocol.Envelope) *protocol.Envelope {
	return protocol.NewResponse(env.ID, map[string]any{"subscriptions": c.srv.db.SubscriptionsOf(c.user.ID)})
}

func (c *conn) subscriptionRemove(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.SubscriptionRemove](env)
	if errEnv != nil {
		return errEnv
	}
	if err := c.srv.db.Unsubscribe(c.user.ID, req.HospitalID); err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.Empty{})
}

func (c *conn) staffSubscribers(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	donors := c.srv.db.DonorsOfHospital(h.ID)
	if donors == nil {
		donors = []model.DonorProfile{}
	}
	return protocol.NewResponse(env.ID, api.SubscribersResult{Donors: donors})
}

func (c *conn) staffQRGet(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	token, err := c.srv.db.EnsureQR(h.ID)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.QRResult{Token: token, HospitalID: h.ID})
}

func (c *conn) staffQRRotate(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	token, err := c.srv.db.RotateQR(h.ID)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.QRResult{Token: token, HospitalID: h.ID})
}

// ---------- mother & child ----------

func (c *conn) childCreate(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.ChildCreate](env)
	if errEnv != nil {
		return errEnv
	}
	if !req.Consent {
		return c.bad(env.ID, "le consentement du parent ou tuteur est obligatoire")
	}
	if trimSpace(req.FullName) == "" || req.BirthDate.IsZero() {
		return c.bad(env.ID, "nom et date de naissance obligatoires")
	}
	child, err := c.srv.db.CreateChild(model.Child{
		GuardianID: c.user.ID, FullName: req.FullName, BirthDate: req.BirthDate.UTC(), Sex: req.Sex,
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"child": child})
}

func (c *conn) childList(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.ChildList](env)
	if errEnv != nil {
		return errEnv
	}
	if req.ChildID != "" {
		child, ok := c.srv.db.Child(req.ChildID)
		if !ok || child.GuardianID != c.user.ID {
			return protocol.NewError(env.ID, protocol.CodeNotFound, "enfant introuvable")
		}
		return protocol.NewResponse(env.ID, map[string]any{"children": []model.Child{child}})
	}
	return protocol.NewResponse(env.ID, map[string]any{"children": c.srv.db.ChildrenOf(c.user.ID)})
}

func (c *conn) vaccinationList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.VaccinationList](env)
	if errEnv != nil {
		return errEnv
	}
	if req.ChildID == "" {
		if c.user.Role != model.RoleClient {
			return c.bad(env.ID, "précisez l'enfant")
		}
		vaccinations := c.srv.db.VaccinationsOfGuardian(c.user.ID)
		return protocol.NewResponse(env.ID, map[string]any{"vaccinations": vaccinations})
	}
	child, ok := c.srv.db.Child(req.ChildID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "enfant introuvable")
	}
	if c.user.Role == model.RoleClient && child.GuardianID != c.user.ID {
		return c.forbid(env.ID, "cet enfant n'est pas rattaché à votre compte")
	}
	if c.user.Role != model.RoleClient && c.user.Role != model.RoleHospital {
		return c.forbid(env.ID, "accès non autorisé")
	}
	vaccinations := c.srv.db.VaccinationsOfChild(child.ID)
	reminders := c.srv.db.RemindersOf(child.GuardianID)
	return protocol.NewResponse(env.ID, api.VaccinationResult{Child: child, Vaccinations: vaccinations, Reminders: reminders})
}

func (c *conn) reminderList(env *protocol.Envelope) *protocol.Envelope {
	return protocol.NewResponse(env.ID, map[string]any{"reminders": c.srv.db.RemindersOf(c.user.ID)})
}

func (c *conn) reminderDone(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.ReminderDone](env)
	if errEnv != nil {
		return errEnv
	}
	if err := c.srv.db.CompleteReminder(c.user.ID, req.ID); err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.Empty{})
}
