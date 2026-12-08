package server

import (
	"time"

	"hemora/server/internal/api"
	"hemora/server/internal/geo"
	"hemora/server/internal/model"
	"hemora/server/internal/protocol"
)

func (c *conn) stockUpdate(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.StockUpdate](env)
	if errEnv != nil {
		return errEnv
	}
	if geo.Group(req.BloodGroup, req.Rh) == "" {
		return c.bad(env.ID, "groupe sanguin invalide")
	}
	if req.Units < 0 {
		return c.bad(env.ID, "la quantité ne peut pas être négative")
	}
	item, err := c.srv.db.SetStock(h.ID, req.BloodGroup, req.Rh, req.Units)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	c.srv.engine.BroadcastStock(item)
	return protocol.NewResponse(env.ID, map[string]any{"item": item})
}

// ---------- blood requests ----------

func (c *conn) requestCreate(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.RequestCreate](env)
	if errEnv != nil {
		return errEnv
	}
	if geo.Group(req.BloodGroup, req.Rh) == "" {
		return c.bad(env.ID, "groupe sanguin invalide")
	}
	if req.Units <= 0 || req.Units > 20 {
		return c.bad(env.ID, "quantité invalide (1 à 20 poches)")
	}
	switch req.Urgency {
	case "", "critical", "urgent", "planned":
	default:
		return c.bad(env.ID, "degré d'urgence inconnu")
	}
	if req.Urgency == "" {
		req.Urgency = "urgent"
	}

	hospitalID := req.HospitalID
	createdBy := c.user.ID
	patientID := trimSpace(req.PatientID)
	patientName := trimSpace(req.PatientName)
	if patientID != "" {
		patient, ok := c.srv.db.UserByID(patientID)
		if !ok || patient.Role != model.RoleClient {
			return c.bad(env.ID, "patient rattaché inconnu (compte client attendu)")
		}
		if patientName == "" {
			patientName = patient.FullName
		}
	}

	// D2 : la demande de sang est un acte hospitalier. Un client ne peut pas en
	// créer, même pour un proche ; il propose un don ou une collecte.
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	if hospitalID != "" && hospitalID != h.ID {
		return c.forbid(env.ID, "vous ne pouvez pas créer une demande pour un autre hôpital")
	}
	hospitalID = h.ID
	if _, ok := c.srv.db.Hospital(hospitalID); !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "hôpital introuvable")
	}

	item, err := c.srv.db.CreateRequest(model.BloodRequest{
		HospitalID: hospitalID, CreatedBy: createdBy, BloodGroup: req.BloodGroup, Rh: req.Rh,
		Units: req.Units, Urgency: req.Urgency, Note: req.Note, PatientID: patientID,
		PatientName: patientName,
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	c.srv.engine.Announce(item.ID)
	return protocol.NewResponse(env.ID, api.RequestResult{Request: item})
}

func (c *conn) requestList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.RequestList](env)
	if errEnv != nil {
		return errEnv
	}
	var items []model.BloodRequest
	switch c.user.Role {
	case model.RoleHospital:
		h, errEnv := c.requireStaff(env)
		if errEnv != nil {
			return errEnv
		}
		items = c.srv.db.ListRequests(h.ID, "")
	case model.RoleClient:
		items = c.srv.db.ListRequests("", c.user.ID)
	default:
		return protocol.NewResponse(env.ID, map[string]any{"requests": []model.BloodRequest{}})
	}
	if req.Scope == "open" && c.user.Role == model.RoleHospital {
		items = c.srv.db.ListRequests("", "", "searching", "donor_found")
	}
	return protocol.NewResponse(env.ID, map[string]any{"requests": items})
}

func (c *conn) requestGet(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[idRequest](env)
	if errEnv != nil {
		return errEnv
	}
	r, ok := c.srv.db.Request(req.ID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "demande introuvable")
	}
	allowed := false
	switch c.user.Role {
	case model.RoleHospital:
		if h, ok := c.staffHospital(); ok && h.ID == r.HospitalID {
			allowed = true
		}
	case model.RoleClient:
		// Un client ne voit une demande que s'il a été sollicité pour elle.
		for _, o := range c.srv.db.OffersByRequest(r.ID) {
			if o.DonorID == c.user.ID {
				allowed = true
				break
			}
		}
	}
	if !allowed {
		return c.forbid(env.ID, "accès non autorisé à cette demande")
	}

	res := api.RequestResult{Request: r}
	if c.user.Role == model.RoleHospital {
		for _, o := range c.srv.db.OffersByRequest(r.ID) {
			donor, ok := c.srv.db.DonorProfile(o.DonorID)
			if !ok {
				continue
			}
			res.Offers = append(res.Offers, api.OfferView{Offer: o, Request: r, Donor: &donor})
		}
	}
	return protocol.NewResponse(env.ID, res)
}

func (c *conn) requestClose(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.RequestClose](env)
	if errEnv != nil {
		return errEnv
	}
	if req.Status != "cancelled" && req.Status != "fulfilled" {
		return c.bad(env.ID, "statut de clôture invalide")
	}
	r, ok := c.srv.db.Request(req.ID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "demande introuvable")
	}
	allowed := false
	if c.user.Role == model.RoleHospital {
		if h, ok := c.staffHospital(); ok && h.ID == r.HospitalID {
			allowed = true
		}
	}
	if c.user.Role == model.RoleClient && r.PatientID == c.user.ID {
		allowed = true
	}
	if !allowed {
		return c.forbid(env.ID, "action non autorisée")
	}
	reason := "Demande clôturée par l'hôpital"
	if c.user.Role == model.RoleClient {
		reason = "Demande clôturée par la famille"
	}
	closed, err := c.srv.engine.Cancel(req.ID, req.Status, reason)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, map[string]any{"request": closed})
}

// ---------- donations & results ----------

func (c *conn) donationRecord(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.DonationRecord](env)
	if errEnv != nil {
		return errEnv
	}
	donor, ok := c.srv.db.DonorProfile(req.DonorID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "donneur introuvable")
	}
	group, rh := req.BloodGroup, req.Rh
	if group == "" {
		group, rh = donor.BloodGroup, donor.Rh
	}
	if geo.Group(group, rh) == "" {
		return c.bad(env.ID, "groupe sanguin invalide")
	}
	at := time.Now().UTC()
	if req.DonatedAt != nil {
		at = req.DonatedAt.UTC()
	}
	donation, err := c.srv.db.AddDonation(model.Donation{
		DonorID: donor.UserID, HospitalID: h.ID, DonatedAt: at,
		BloodGroup: group, Rh: rh, Appointment: req.AppointmentID,
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	if req.AppointmentID != "" {
		_, _ = c.srv.db.SetAppointmentStatus(req.AppointmentID, "done")
	}
	_ = c.srv.db.SetAvailability(donor.UserID, false)

	// D3 : le parcours se termine à l'enregistrement du don, il n'y a plus de
	// livraison. Le don clôt la demande en cours pour laquelle ce donneur avait
	// accepté d'être sollicité.
	for _, r := range c.srv.db.ListRequests(h.ID, "", "donor_found") {
		for _, o := range c.srv.db.OffersByRequest(r.ID) {
			if o.DonorID == donor.UserID && o.Status == "accepted" {
				_, _ = c.srv.engine.Cancel(r.ID, "fulfilled", "Don enregistré par l'hôpital")
				break
			}
		}
	}

	n, _ := c.srv.db.AddNotification(model.Notification{
		UserID: donor.UserID, Kind: "donation", Title: "Don enregistré",
		Body: "Merci ! Votre don du " + at.Local().Format("02/01/2006") + " a été enregistré par " + h.Name + ".",
	})
	c.srv.hub.SendUser(donor.UserID, protocol.NewEvent("notification", api.EventNotification{Notification: n}))
	return protocol.NewResponse(env.ID, map[string]any{"donation": donation})
}

func (c *conn) resultSubmit(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.ResultSubmit](env)
	if errEnv != nil {
		return errEnv
	}
	if req.DonationID == "" || req.DonorID == "" {
		return c.bad(env.ID, "don et donneur obligatoires")
	}
	owned := false
	for _, d := range c.srv.db.DonationsOf(req.DonorID) {
		if d.ID == req.DonationID && d.HospitalID == h.ID {
			owned = true
			break
		}
	}
	if !owned {
		return c.forbid(env.ID, "ce don n'appartient pas à votre hôpital")
	}
	result, err := c.srv.db.AddTestResult(model.TestResult{
		DonationID: req.DonationID, DonorID: req.DonorID, HospitalID: h.ID,
		HIV: req.HIV, HepatitisB: req.HepatitisB, HepatitisC: req.HepatitisC,
		Syphilis: req.Syphilis, Malaria: req.Malaria, Hemoglobin: req.Hemoglobin, Notes: req.Notes,
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	n, _ := c.srv.db.AddNotification(model.Notification{
		UserID: req.DonorID, Kind: "results", Title: "Nouvelle information disponible",
		Body: "Vos résultats de dépistage sont disponibles dans votre espace confidentiel.",
	})
	c.srv.hub.SendUser(req.DonorID, protocol.NewEvent("notification", api.EventNotification{Notification: n}))
	return protocol.NewResponse(env.ID, map[string]any{"result": result})
}

// ---------- mother & child (hospital side) ----------

func (c *conn) vaccinationAdd(env *protocol.Envelope) *protocol.Envelope {
	h, errEnv := c.requireStaff(env)
	if errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.VaccinationAdd](env)
	if errEnv != nil {
		return errEnv
	}
	child, ok := c.srv.db.Child(req.ChildID)
	if !ok {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "enfant introuvable")
	}
	if trimSpace(req.Vaccine) == "" || req.DoseNumber <= 0 {
		return c.bad(env.ID, "vaccin et numéro de dose obligatoires")
	}
	at := time.Now().UTC()
	if req.AdministeredAt != nil {
		at = req.AdministeredAt.UTC()
	}
	v, err := c.srv.db.AddVaccination(model.Vaccination{
		ChildID: child.ID, HospitalID: h.ID, Vaccine: req.Vaccine, DoseNumber: req.DoseNumber,
		AdministeredAt: at, NextDueAt: req.NextDueAt, Notes: req.Notes,
	})
	if err != nil {
		return c.storeError(env.ID, err)
	}
	if req.NextDueAt != nil {
		_, _ = c.srv.db.AddReminder(model.Reminder{
			UserID: child.GuardianID, ChildID: child.ID, Kind: "vaccination",
			Message: "Rappel : " + req.Vaccine + " dose " + itoaUnits(req.DoseNumber) + " pour " + child.FullName,
			DueAt:   req.NextDueAt.Add(-48 * time.Hour),
		})
	}
	n, _ := c.srv.db.AddNotification(model.Notification{
		UserID: child.GuardianID, Kind: "vaccination", Title: "Carnet de vaccination mis à jour",
		Body: "Une vaccination a été enregistrée pour " + child.FullName + ".",
	})
	c.srv.hub.SendUser(child.GuardianID, protocol.NewEvent("notification", api.EventNotification{Notification: n}))
	return protocol.NewResponse(env.ID, map[string]any{"vaccination": v})
}

func itoaUnits(n int) string {
	if n < 10 {
		return string(rune('0' + n))
	}
	return string(rune('0'+n/10)) + string(rune('0'+n%10))
}
