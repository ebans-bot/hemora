package store

import (
	"sort"
	"time"

	"hemora/server/internal/model"
)

// Le client prend l'initiative (docs/modifications-v2.md, D2). Une proposition
// est adressée à un hôpital précis ; rien n'est planifié avant sa décision.

// CreateProposal records a client's proposal. The caller checks the hospital,
// the kind and the form fields.
func (db *DB) CreateProposal(p model.Proposal) (model.Proposal, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Users[p.ClientID]; !ok {
		return model.Proposal{}, ErrNotFound
	}
	if _, ok := db.Data.Hospitals[p.HospitalID]; !ok {
		return model.Proposal{}, ErrNotFound
	}
	if p.CreatedAt.IsZero() {
		p.CreatedAt = time.Now().UTC()
	}
	if p.Status == "" {
		p.Status = model.ProposalPending
	}
	db.Data.Proposals[p.ID] = p
	return db.enrichProposalLocked(p), db.saveLocked()
}

// Proposal returns one proposal, enriched with the client and hospital names.
func (db *DB) Proposal(id string) (model.Proposal, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	p, ok := db.Data.Proposals[id]
	if !ok {
		return model.Proposal{}, false
	}
	return db.enrichProposalLocked(p), true
}

// ProposalsOfClient lists the proposals a client sent, newest first.
func (db *DB) ProposalsOfClient(clientID, status string) []model.Proposal {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Proposal, 0)
	for _, p := range db.Data.Proposals {
		if p.ClientID != clientID {
			continue
		}
		if status != "" && p.Status != status {
			continue
		}
		out = append(out, db.enrichProposalLocked(p))
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

// ProposalsOfHospital lists the proposals addressed to one hospital. This is
// the queue the hospital works through on its "Propositions" screen.
func (db *DB) ProposalsOfHospital(hospitalID, status string) []model.Proposal {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Proposal, 0)
	for _, p := range db.Data.Proposals {
		if p.HospitalID != hospitalID {
			continue
		}
		if status != "" && p.Status != status {
			continue
		}
		out = append(out, db.enrichProposalLocked(p))
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

// DecideProposal records the hospital's answer. Only a pending proposal can be
// decided: a proposal is settled once.
func (db *DB) DecideProposal(id string, accept bool, note, decidedBy string) (model.Proposal, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	p, ok := db.Data.Proposals[id]
	if !ok {
		return model.Proposal{}, ErrNotFound
	}
	if p.Status != model.ProposalPending {
		return model.Proposal{}, ErrConflict
	}
	now := time.Now().UTC()
	if accept {
		p.Status = model.ProposalAccepted
	} else {
		p.Status = model.ProposalRefused
	}
	p.DecisionNote = note
	p.DecidedBy = decidedBy
	p.DecidedAt = &now
	db.Data.Proposals[id] = p
	return db.enrichProposalLocked(p), db.saveLocked()
}

// AttachProposal links the object created by an acceptance: the appointment of
// an accepted donation, or the campaign of an accepted collection.
func (db *DB) AttachProposal(id, appointmentID, campaignID string) (model.Proposal, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	p, ok := db.Data.Proposals[id]
	if !ok {
		return model.Proposal{}, ErrNotFound
	}
	if appointmentID != "" {
		p.AppointmentID = appointmentID
	}
	if campaignID != "" {
		p.CampaignID = campaignID
	}
	db.Data.Proposals[id] = p
	return db.enrichProposalLocked(p), db.saveLocked()
}

// CancelProposal lets a client withdraw a proposal that is still pending.
func (db *DB) CancelProposal(id, clientID string) (model.Proposal, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	p, ok := db.Data.Proposals[id]
	if !ok || p.ClientID != clientID {
		return model.Proposal{}, ErrNotFound
	}
	if p.Status != model.ProposalPending {
		return model.Proposal{}, ErrConflict
	}
	p.Status = model.ProposalCancelled
	db.Data.Proposals[id] = p
	return db.enrichProposalLocked(p), db.saveLocked()
}

// enrichProposalLocked fills the derived display fields. The caller holds db.mu.
func (db *DB) enrichProposalLocked(p model.Proposal) model.Proposal {
	if u, ok := db.Data.Users[p.ClientID]; ok {
		p.ClientName, p.ClientPhone = u.FullName, u.Phone
	}
	if h, ok := db.Data.Hospitals[p.HospitalID]; ok {
		p.Hospital = h.Name
	}
	return p
}
