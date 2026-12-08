package server

import (
	"time"

	"hemora/server/internal/api"
	"hemora/server/internal/auth"
	"hemora/server/internal/geo"
	"hemora/server/internal/model"
	"hemora/server/internal/protocol"
)

// Parcours de proposition (docs/modifications-v2.md, D2) : le client adresse une
// proposition de don ou de collecte à un hôpital, qui accepte ou refuse. Rien
// n'est planifié sans sa décision.

// proposalCreate reçoit le formulaire rempli par le client.
func (c *conn) proposalCreate(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.ProposalCreate](env)
	if errEnv != nil {
		return errEnv
	}

	hospital, ok := c.srv.db.Hospital(req.HospitalID)
	if !ok || !hospital.Validated {
		return c.bad(env.ID, "hôpital inconnu ou non validé")
	}

	p := model.Proposal{
		ID:           auth.NewID("prp_"),
		ClientID:     c.user.ID,
		HospitalID:   hospital.ID,
		Kind:         req.Kind,
		Status:       model.ProposalPending,
		PreferredAt:  req.PreferredAt,
		SlotHint:     trimSpace(req.SlotHint),
		Zone:         trimSpace(req.Zone),
		Message:      trimSpace(req.Message),
		Participants: req.Participants,
		CreatedAt:    time.Now().UTC(),
	}

	switch req.Kind {
	case model.ProposalDonation:
		group, rh := req.BloodGroup, req.Rh
		if group == "" || rh == "" {
			if profile, ok := c.srv.db.DonorProfile(c.user.ID); ok {
				group, rh = profile.BloodGroup, profile.Rh
			}
		}
		if geo.Group(group, rh) == "" {
			return c.bad(env.ID, "groupe sanguin invalide (O, A, B, AB et rhésus + ou -)")
		}
		p.BloodGroup, p.Rh = group, rh
	case model.ProposalCampaign:
		if p.Zone == "" {
			return c.bad(env.ID, "la zone de la collecte est obligatoire")
		}
		if p.Participants < 0 {
			return c.bad(env.ID, "nombre de participants invalide")
		}
	default:
		return c.bad(env.ID, "type de proposition inconnu (donation ou campaign)")
	}

	created, err := c.srv.db.CreateProposal(p)
	if err != nil {
		return c.storeError(env.ID, err)
	}

	body := "Nouvelle proposition de don de " + created.ClientName
	if created.Kind == model.ProposalCampaign {
		body = "Nouvelle proposition de collecte de " + created.ClientName + " (" + created.Zone + ")"
	}
	for _, staffID := range c.srv.db.StaffOfHospital(hospital.ID) {
		c.notifyUser(staffID, "proposal", "Proposition reçue", body)
	}
	return protocol.NewResponse(env.ID, api.ProposalResult{Proposal: created})
}

// proposalList renvoie les propositions du client, ou la file de l'hôpital.
func (c *conn) proposalList(env *protocol.Envelope) *protocol.Envelope {
	req, errEnv := decode[api.ProposalList](env)
	if errEnv != nil {
		return errEnv
	}
	switch c.user.Role {
	case model.RoleClient:
		return protocol.NewResponse(env.ID, api.ProposalResult{
			Proposals: c.srv.db.ProposalsOfClient(c.user.ID, req.Status),
		})
	case model.RoleHospital:
		hospital, ok := c.staffHospital()
		if !ok {
			return c.forbid(env.ID, "compte non rattaché à un hôpital")
		}
		return protocol.NewResponse(env.ID, api.ProposalResult{
			Proposals: c.srv.db.ProposalsOfHospital(hospital.ID, req.Status),
		})
	}
	return c.forbid(env.ID, "rôle non autorisé")
}

// proposalDecide enregistre la décision de l'hôpital et crée l'objet attendu :
// un rendez-vous pour un don accepté, une campagne pour une collecte acceptée.
func (c *conn) proposalDecide(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleHospital); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.ProposalDecide](env)
	if errEnv != nil {
		return errEnv
	}
	hospital, ok := c.staffHospital()
	if !ok {
		return c.forbid(env.ID, "compte non rattaché à un hôpital")
	}
	proposal, ok := c.srv.db.Proposal(req.ID)
	if !ok || proposal.HospitalID != hospital.ID {
		return protocol.NewError(env.ID, protocol.CodeNotFound, "proposition introuvable")
	}
	if proposal.Status != model.ProposalPending {
		return protocol.NewError(env.ID, protocol.CodeConflict, "cette proposition a déjà été traitée")
	}

	note := trimSpace(req.Note)
	if !req.Accept && note == "" {
		return c.bad(env.ID, "un refus doit être motivé")
	}

	decided, err := c.srv.db.DecideProposal(proposal.ID, req.Accept, note, c.user.ID)
	if err != nil {
		return c.storeError(env.ID, err)
	}

	if !req.Accept {
		c.notifyUser(proposal.ClientID, "proposal", "Proposition refusée",
			hospital.Name+" n'a pas retenu votre proposition : "+note)
		return protocol.NewResponse(env.ID, api.ProposalResult{Proposal: decided})
	}

	now := time.Now().UTC()
	appointmentID, campaignID := "", ""

	if decided.Kind == model.ProposalDonation {
		slot := now.AddDate(0, 0, 3)
		if req.ScheduledAt != nil {
			slot = req.ScheduledAt.UTC()
		} else if decided.PreferredAt != nil {
			slot = decided.PreferredAt.UTC()
		}
		appointment, err := c.srv.db.CreateAppointment(model.Appointment{
			ID:          auth.NewID("apt_"),
			DonorID:     decided.ClientID,
			HospitalID:  decided.HospitalID,
			ScheduledAt: slot,
			Status:      "booked",
			Note:        decided.Message,
			ProposalID:  decided.ID,
			CreatedAt:   now,
		})
		if err != nil {
			return c.storeError(env.ID, err)
		}
		appointmentID = appointment.ID
		c.notifyUser(decided.ClientID, "proposal", "Proposition acceptée",
			hospital.Name+" a accepté votre don. Rendez-vous le "+slot.Local().Format("02/01/2006 à 15:04")+".")
	} else {
		start := now.AddDate(0, 0, 7)
		if decided.PreferredAt != nil {
			start = decided.PreferredAt.UTC()
		}
		title := req.CampaignTitle
		if trimSpace(title) == "" {
			title = "Collecte — " + decided.Zone
		}
		campaign, err := c.srv.db.CreateCampaign(model.Campaign{
			ID:            auth.NewID("cmp_"),
			HospitalID:    decided.HospitalID,
			Title:         trimSpace(title),
			Theme:         "collecte",
			Audience:      []string{"all"},
			Description:   "Campagne de collecte proposée par " + decided.ClientName,
			Location:      decided.Zone,
			StartsAt:      start,
			EndsAt:        start.Add(8 * time.Hour),
			FreeScreening: true,
			ProposalID:    decided.ID,
			CreatedAt:     now,
		})
		if err != nil {
			return c.storeError(env.ID, err)
		}
		campaignID = campaign.ID
		c.notifyUser(decided.ClientID, "proposal", "Proposition acceptée",
			hospital.Name+" organise une collecte dans votre zone : "+decided.Zone+".")
	}

	linked, err := c.srv.db.AttachProposal(decided.ID, appointmentID, campaignID)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	return protocol.NewResponse(env.ID, api.ProposalResult{Proposal: linked})
}

// proposalCancel permet au client de retirer une proposition encore en attente.
func (c *conn) proposalCancel(env *protocol.Envelope) *protocol.Envelope {
	if errEnv := c.requireRole(env, model.RoleClient); errEnv != nil {
		return errEnv
	}
	req, errEnv := decode[api.ProposalCancel](env)
	if errEnv != nil {
		return errEnv
	}
	proposal, err := c.srv.db.CancelProposal(req.ID, c.user.ID)
	if err != nil {
		return c.storeError(env.ID, err)
	}
	for _, staffID := range c.srv.db.StaffOfHospital(proposal.HospitalID) {
		c.notifyUser(staffID, "proposal", "Proposition retirée",
			proposal.ClientName+" a retiré sa proposition.")
	}
	return protocol.NewResponse(env.ID, api.ProposalResult{Proposal: proposal})
}

// notifyUser crée une notification et la pousse si l'utilisateur est connecté.
func (c *conn) notifyUser(userID, kind, title, body string) {
	n, err := c.srv.db.AddNotification(model.Notification{
		UserID: userID, Kind: kind, Title: title, Body: body,
	})
	if err != nil {
		c.srv.log.Error("notification", "err", err)
		return
	}
	c.srv.hub.SendUser(userID, protocol.NewEvent("notification", api.EventNotification{Notification: n}))
}
