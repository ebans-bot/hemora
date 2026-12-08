package store

import (
	"errors"
	"sort"
	"time"

	"hemora/server/internal/auth"
	"hemora/server/internal/model"
)

// DonorProfile returns the profile with the account phone and name filled in.
func (db *DB) DonorProfile(userID string) (model.DonorProfile, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	p, ok := db.Data.Donors[userID]
	if !ok {
		return model.DonorProfile{}, false
	}
	if u, ok := db.Data.Users[userID]; ok {
		p.Phone = u.Phone
		p.FullName = u.FullName
	}
	return p, true
}

// UpsertDonorProfile stores a profile, keeping the account link intact.
func (db *DB) UpsertDonorProfile(p model.DonorProfile) (model.DonorProfile, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Users[p.UserID]; !ok {
		return model.DonorProfile{}, ErrNotFound
	}
	if old, ok := db.Data.Donors[p.UserID]; ok {
		p.AnalysesHash = old.AnalysesHash
		if p.TotalDonations == 0 {
			p.TotalDonations = old.TotalDonations
		}
		if p.LastDonationAt == nil {
			p.LastDonationAt = old.LastDonationAt
		}
		if p.EligibleAt == nil {
			p.EligibleAt = old.EligibleAt
		}
	}
	db.Data.Donors[p.UserID] = p
	return db.withContact(p), db.saveLocked()
}

func (db *DB) withContact(p model.DonorProfile) model.DonorProfile {
	if u, ok := db.Data.Users[p.UserID]; ok {
		p.Phone = u.Phone
		p.FullName = u.FullName
	}
	return p
}

func (db *DB) SetAvailability(userID string, available bool) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	p, ok := db.Data.Donors[userID]
	if !ok {
		return ErrNotFound
	}
	p.Available = available
	db.Data.Donors[userID] = p
	return db.saveLocked()
}

func (db *DB) SetDonorLocation(userID string, lat, lng float64, city string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	p, ok := db.Data.Donors[userID]
	if !ok {
		return ErrNotFound
	}
	p.Lat, p.Lng = lat, lng
	if city != "" {
		p.City = city
	}
	db.Data.Donors[userID] = p
	return db.saveLocked()
}

// ListDonors returns every donor profile with account data attached.
func (db *DB) ListDonors() []model.DonorProfile {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.DonorProfile, 0, len(db.Data.Donors))
	for _, p := range db.Data.Donors {
		out = append(out, db.withContact(p))
	}
	sort.Slice(out, func(i, j int) bool { return out[i].UserID < out[j].UserID })
	return out
}

// DonorsOfHospital lists the donors subscribed to a centre.
func (db *DB) DonorsOfHospital(hospitalID string) []model.DonorProfile {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.DonorProfile, 0)
	for _, s := range db.Data.Subs {
		if s.HospitalID != hospitalID || s.UserID == "" {
			continue
		}
		p, ok := db.Data.Donors[s.UserID]
		if !ok {
			continue
		}
		out = append(out, db.withContact(p))
	}
	sort.Slice(out, func(i, j int) bool { return out[i].FullName < out[j].FullName })
	return out
}

// SetAnalysesPassword protects the donor's test results with a password.
func (db *DB) SetAnalysesPassword(userID, password string) error {
	if len(password) < 4 {
		return errors.New("mot de passe trop court (4 caractères minimum)")
	}
	hash, err := auth.HashPassword(password)
	if err != nil {
		return err
	}
	db.mu.Lock()
	defer db.mu.Unlock()
	p, ok := db.Data.Donors[userID]
	if !ok {
		return ErrNotFound
	}
	p.AnalysesLocked = true
	p.AnalysesHash = hash
	db.Data.Donors[userID] = p
	return db.saveLocked()
}

// CheckAnalysesPassword verifies the password used to unmask results.
func (db *DB) CheckAnalysesPassword(userID, password string) bool {
	db.mu.RLock()
	defer db.mu.RUnlock()
	p, ok := db.Data.Donors[userID]
	return ok && p.AnalysesLocked && auth.CheckPassword(p.AnalysesHash, password)
}

// AddDonation records a gift and updates the 90-day eligibility window.
func (db *DB) AddDonation(d model.Donation) (model.Donation, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if d.ID == "" {
		d.ID = auth.NewID("don_")
	}
	if d.DonatedAt.IsZero() {
		d.DonatedAt = time.Now().UTC()
	}
	if d.Status == "" {
		d.Status = "validated"
	}
	db.Data.Donations[d.ID] = d
	if p, ok := db.Data.Donors[d.DonorID]; ok {
		at := d.DonatedAt
		eligible := at.Add(90 * 24 * time.Hour)
		p.LastDonationAt = &at
		p.EligibleAt = &eligible
		p.TotalDonations++
		db.Data.Donors[d.DonorID] = p
	}
	return d, db.saveLocked()
}

func (db *DB) DonationsOf(donorID string) []model.Donation {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Donation, 0)
	for _, d := range db.Data.Donations {
		if d.DonorID == donorID {
			out = append(out, d)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].DonatedAt.After(out[j].DonatedAt) })
	return out
}

// AddTestResult stores the hospital screening results for a donation.
func (db *DB) AddTestResult(r model.TestResult) (model.TestResult, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if r.ID == "" {
		r.ID = auth.NewID("res_")
	}
	if r.CreatedAt.IsZero() {
		r.CreatedAt = time.Now().UTC()
	}
	db.Data.Results[r.ID] = r
	return r, db.saveLocked()
}

// TestResultsOf returns the results of a donor, newest first.
func (db *DB) TestResultsOf(donorID string) []model.TestResult {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.TestResult, 0)
	for _, r := range db.Data.Results {
		if r.DonorID == donorID {
			out = append(out, r)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.After(out[j].CreatedAt) })
	return out
}

// LatestTestResult returns the most recent screening of a donor.
func (db *DB) LatestTestResult(donorID string) (model.TestResult, bool) {
	list := db.TestResultsOf(donorID)
	if len(list) == 0 {
		return model.TestResult{}, false
	}
	return list[0], true
}
