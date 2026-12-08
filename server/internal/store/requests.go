package store

import (
	"errors"
	"sort"
	"time"

	"hemora/server/internal/auth"
	"hemora/server/internal/model"
)

// ErrInvalidState is returned when a transition is not allowed.
var ErrInvalidState = errors.New("état incompatible avec cette action")

// CreateRequest stores a new blood request.
func (db *DB) CreateRequest(r model.BloodRequest) (model.BloodRequest, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if r.ID == "" {
		r.ID = auth.NewID("req_")
	}
	if r.Status == "" {
		r.Status = "searching"
	}
	if r.CreatedAt.IsZero() {
		r.CreatedAt = nowUTC()
	}
	r.UpdatedAt = r.CreatedAt
	db.Data.Requests[r.ID] = r
	if h, ok := db.Data.Hospitals[r.HospitalID]; ok {
		r.Hospital = h.Name
	}
	return r, db.saveLocked()
}

func (db *DB) Request(id string) (model.BloodRequest, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	r, ok := db.Data.Requests[id]
	if !ok {
		return model.BloodRequest{}, false
	}
	if h, ok := db.Data.Hospitals[r.HospitalID]; ok {
		r.Hospital = h.Name
	}
	return r, true
}

// ListRequests filters by hospital, patient and status (empty means all).
func (db *DB) ListRequests(hospitalID, patientID string, statuses ...string) []model.BloodRequest {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.BloodRequest, 0)
	for _, r := range db.Data.Requests {
		if hospitalID != "" && r.HospitalID != hospitalID {
			continue
		}
		if patientID != "" && r.PatientID != patientID {
			continue
		}
		if len(statuses) > 0 {
			found := false
			for _, s := range statuses {
				if r.Status == s {
					found = true
					break
				}
			}
			if !found {
				continue
			}
		}
		if h, ok := db.Data.Hospitals[r.HospitalID]; ok {
			r.Hospital = h.Name
		}
		out = append(out, r)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

// UpdateRequest persists a changed request.
func (db *DB) UpdateRequest(r model.BloodRequest) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Requests[r.ID]; !ok {
		return ErrNotFound
	}
	r.UpdatedAt = nowUTC()
	db.Data.Requests[r.ID] = r
	return db.saveLocked()
}

// CloseRequest ends the search (fulfilled or cancelled).
func (db *DB) CloseRequest(id, status string) (model.BloodRequest, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	r, ok := db.Data.Requests[id]
	if !ok {
		return model.BloodRequest{}, ErrNotFound
	}
	closed := nowUTC()
	r.Status = status
	r.ClosedAt = &closed
	r.UpdatedAt = closed
	db.Data.Requests[id] = r
	for oid, o := range db.Data.Offers {
		if o.RequestID == id && o.Status == "sent" {
			o.Status = "cancelled"
			db.Data.Offers[oid] = o
		}
	}
	return r, db.saveLocked()
}

// ---------- alert offers ----------

// CreateOffers stores a batch of offers in one write.
func (db *DB) CreateOffers(offers []model.AlertOffer) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	for _, o := range offers {
		if o.ID == "" {
			o.ID = auth.NewID("alt_")
		}
		if o.SentAt.IsZero() {
			o.SentAt = nowUTC()
		}
		db.Data.Offers[o.ID] = o
	}
	return db.saveLocked()
}

// OffersByRequest lists the offers, newest tier first.
func (db *DB) OffersByRequest(requestID string) []model.AlertOffer {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.AlertOffer, 0)
	for _, o := range db.Data.Offers {
		if o.RequestID == requestID {
			out = append(out, o)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].SentAt.Before(out[j].SentAt) })
	return out
}

// OffersOfDonor lists the offers sent to one donor, newest first.
func (db *DB) OffersOfDonor(donorID string, limit int) []model.AlertOffer {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.AlertOffer, 0)
	for _, o := range db.Data.Offers {
		if o.DonorID == donorID {
			out = append(out, o)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].SentAt.After(out[j].SentAt) })
	if limit > 0 && len(out) > limit {
		out = out[:limit]
	}
	return out
}

// Offer returns a single offer.
func (db *DB) Offer(id string) (model.AlertOffer, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	o, ok := db.Data.Offers[id]
	return o, ok
}

// RespondOffer records an acceptance or a refusal. Accepting closes the other
// pending offers of the same request.
func (db *DB) RespondOffer(offerID, donorID string, accept bool) (model.AlertOffer, model.BloodRequest, []model.AlertOffer, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	o, ok := db.Data.Offers[offerID]
	if !ok {
		return model.AlertOffer{}, model.BloodRequest{}, nil, ErrNotFound
	}
	if o.DonorID != donorID {
		return model.AlertOffer{}, model.BloodRequest{}, nil, ErrConflict
	}
	if o.Status != "sent" {
		return model.AlertOffer{}, model.BloodRequest{}, nil, ErrInvalidState
	}
	r, ok := db.Data.Requests[o.RequestID]
	if !ok {
		return model.AlertOffer{}, model.BloodRequest{}, nil, ErrNotFound
	}
	at := nowUTC()
	o.RespondAt = &at
	cancelled := make([]model.AlertOffer, 0)
	if !accept {
		o.Status = "declined"
		db.Data.Offers[offerID] = o
		return o, r, cancelled, db.saveLocked()
	}

	o.Status = "accepted"
	db.Data.Offers[offerID] = o
	r.Accepted++
	r.Status = "donor_found"
	r.UpdatedAt = at
	db.Data.Requests[r.ID] = r
	for oid, other := range db.Data.Offers {
		if other.RequestID == r.ID && other.ID != offerID && other.Status == "sent" {
			other.Status = "cancelled"
			responded := at
			other.RespondAt = &responded
			db.Data.Offers[oid] = other
			cancelled = append(cancelled, other)
		}
	}
	return o, r, cancelled, db.saveLocked()
}

// EscalateRequest moves a request to the next radius tier and expires the
// offers of the previous one.
func (db *DB) EscalateRequest(requestID string, tier int, radiusKm float64) (model.BloodRequest, []model.AlertOffer, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	r, ok := db.Data.Requests[requestID]
	if !ok {
		return model.BloodRequest{}, nil, ErrNotFound
	}
	if r.Status != "searching" {
		return model.BloodRequest{}, nil, ErrInvalidState
	}
	at := nowUTC()
	expired := make([]model.AlertOffer, 0)
	for oid, o := range db.Data.Offers {
		if o.RequestID == requestID && o.Status == "sent" {
			o.Status = "expired"
			o.RespondAt = &at
			db.Data.Offers[oid] = o
			expired = append(expired, o)
		}
	}
	r.Tier = tier
	r.RadiusKm = radiusKm
	r.UpdatedAt = at
	db.Data.Requests[requestID] = r
	return r, expired, db.saveLocked()
}

// SetRequestTier updates the radius metadata without expiring anything.
func (db *DB) SetRequestTier(requestID string, tier int, radiusKm float64) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	r, ok := db.Data.Requests[requestID]
	if !ok {
		return ErrNotFound
	}
	r.Tier = tier
	r.RadiusKm = radiusKm
	r.UpdatedAt = nowUTC()
	db.Data.Requests[requestID] = r
	return db.saveLocked()
}

// PendingOffers lists the offers still waiting for an answer.
func (db *DB) PendingOffers(requestID string) []model.AlertOffer {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.AlertOffer, 0)
	for _, o := range db.Data.Offers {
		if o.RequestID == requestID && o.Status == "sent" {
			out = append(out, o)
		}
	}
	return out
}

// MarkOfferReminded flags that the SMS fallback was sent.
func (db *DB) MarkOfferReminded(offerID string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	o, ok := db.Data.Offers[offerID]
	if !ok {
		return ErrNotFound
	}
	at := nowUTC()
	o.RemindedAt = &at
	o.Channel = "sms"
	db.Data.Offers[offerID] = o
	return db.saveLocked()
}

// ---------- appointments ----------

// CreateAppointment books a slot and computes the early warning.
func (db *DB) CreateAppointment(a model.Appointment) (model.Appointment, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if a.ID == "" {
		a.ID = auth.NewID("apt_")
	}
	if a.Status == "" {
		a.Status = "booked"
	}
	if a.CreatedAt.IsZero() {
		a.CreatedAt = nowUTC()
	}
	if p, ok := db.Data.Donors[a.DonorID]; ok {
		if p.EligibleAt != nil && a.ScheduledAt.Before(*p.EligibleAt) {
			a.EarlyWarning = true
		}
		if u, ok := db.Data.Users[a.DonorID]; ok {
			a.DonorName = u.FullName
		}
	}
	if h, ok := db.Data.Hospitals[a.HospitalID]; ok {
		a.Hospital = h.Name
	}
	db.Data.Appointments[a.ID] = a
	return a, db.saveLocked()
}

// ListAppointments filters by donor and/or hospital.
func (db *DB) ListAppointments(donorID, hospitalID string) []model.Appointment {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Appointment, 0)
	for _, a := range db.Data.Appointments {
		if donorID != "" && a.DonorID != donorID {
			continue
		}
		if hospitalID != "" && a.HospitalID != hospitalID {
			continue
		}
		if h, ok := db.Data.Hospitals[a.HospitalID]; ok {
			a.Hospital = h.Name
		}
		if u, ok := db.Data.Users[a.DonorID]; ok {
			a.DonorName = u.FullName
		}
		out = append(out, a)
	}
	sort.Slice(out, func(i, j int) bool {
		if donorID != "" {
			return out[i].ScheduledAt.After(out[j].ScheduledAt)
		}
		return out[i].ScheduledAt.Before(out[j].ScheduledAt)
	})
	return out
}

// Appointment returns one slot.
func (db *DB) Appointment(id string) (model.Appointment, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	a, ok := db.Data.Appointments[id]
	return a, ok
}

// SetAppointmentStatus updates the slot state (checked_in, done, cancelled…).
func (db *DB) SetAppointmentStatus(id, status string) (model.Appointment, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	a, ok := db.Data.Appointments[id]
	if !ok {
		return model.Appointment{}, ErrNotFound
	}
	a.Status = status
	db.Data.Appointments[id] = a
	return a, db.saveLocked()
}

// DueReminders returns booked appointments happening in the next window and
// not reminded yet. Used by the reminder scheduler.
func (db *DB) DueReminders(window time.Duration) []model.Appointment {
	db.mu.RLock()
	defer db.mu.RUnlock()
	now := time.Now().UTC()
	out := make([]model.Appointment, 0)
	for _, a := range db.Data.Appointments {
		if a.Status != "booked" {
			continue
		}
		if a.ScheduledAt.After(now) && a.ScheduledAt.Before(now.Add(window)) {
			out = append(out, a)
		}
	}
	return out
}
