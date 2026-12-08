package store

import (
	"sort"
	"strings"

	"hemora/server/internal/auth"
	"hemora/server/internal/model"
)

// Hospital returns one facility.
func (db *DB) Hospital(id string) (model.Hospital, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	h, ok := db.Data.Hospitals[id]
	return h, ok
}

// ListHospitals returns the facilities, validated first then by name.
func (db *DB) ListHospitals(validatedOnly bool) []model.Hospital {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Hospital, 0, len(db.Data.Hospitals))
	for _, h := range db.Data.Hospitals {
		if validatedOnly && !h.Validated {
			continue
		}
		if h.QRToken != "" {
			h.QRToken = ""
		}
		out = append(out, h)
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].Validated != out[j].Validated {
			return out[i].Validated
		}
		return out[i].Name < out[j].Name
	})
	return out
}

// UpdateHospital saves the editable profile of a centre (space dédié).
// CreateHospital enregistre un centre de santé. Sert au démarrage avec une base
// vide : le premier compte hôpital crée son centre et y est rattaché.
func (db *DB) CreateHospital(h model.Hospital) (model.Hospital, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if h.ID == "" {
		h.ID = auth.NewID("hos_")
	}
	if strings.TrimSpace(h.Name) == "" {
		h.Name = "Centre de santé"
	}
	h.Validated = true
	if db.Data.Hospitals == nil {
		db.Data.Hospitals = map[string]model.Hospital{}
	}
	db.Data.Hospitals[h.ID] = h
	return h, db.saveLocked()
}

func (db *DB) UpdateHospital(h model.Hospital) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Hospitals[h.ID]; !ok {
		return ErrNotFound
	}
	db.Data.Hospitals[h.ID] = h
	return db.saveLocked()
}

// HospitalOfStaff returns the centre attached to a hospital account.
func (db *DB) HospitalOfStaff(userID string) (model.Hospital, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	s, ok := db.Data.Staff[userID]
	if !ok {
		return model.Hospital{}, false
	}
	h, ok := db.Data.Hospitals[s.HospitalID]
	return h, ok
}

// AddStaff links an account to a centre.
func (db *DB) AddStaff(userID, hospitalID, position string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Hospitals[hospitalID]; !ok {
		return ErrNotFound
	}
	db.Data.Staff[userID] = model.HospitalStaff{UserID: userID, HospitalID: hospitalID, Position: position}
	return db.saveLocked()
}

// ActivateStaff activates an account and links it to a centre in a single
// atomic write. It is used for the bootstrap account of a real (non-demo)
// database and when a hospital validates a new staff or courier account.
func (db *DB) ActivateStaff(u model.User, hospitalID, position string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Hospitals[hospitalID]; !ok {
		return ErrNotFound
	}
	if position == "" {
		position = "Personnel de santé"
	}
	u.Status = model.StatusActive
	db.Data.Users[u.ID] = u
	db.Data.UsersByPhone[u.Phone] = u.ID
	db.Data.Staff[u.ID] = model.HospitalStaff{UserID: u.ID, HospitalID: hospitalID, Position: position}
	return db.saveLocked()
}

// StaffOfHospital lists the accounts working in a centre.
func (db *DB) StaffOfHospital(hospitalID string) []string {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]string, 0)
	for userID, s := range db.Data.Staff {
		if s.HospitalID == hospitalID {
			out = append(out, userID)
		}
	}
	return out
}

// StaffCount returns the number of accounts attached to a centre. It is used
// to bootstrap a real (non-demo) database: while no staff exists, the first
// hospital account is activated immediately instead of staying pending with
// nobody able to validate it.
func (db *DB) StaffCount() int {
	db.mu.RLock()
	defer db.mu.RUnlock()
	return len(db.Data.Staff)
}

// BootstrapHospital returns the centre that receives the first hospital
// account: Hôpital Central de Yaoundé when present, otherwise the first centre
// sorted by name (deterministic across restarts).
func (db *DB) BootstrapHospital() (model.Hospital, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	if h, ok := db.Data.Hospitals["hos_central"]; ok {
		return h, true
	}
	names := make([]string, 0, len(db.Data.Hospitals))
	for _, h := range db.Data.Hospitals {
		names = append(names, h.Name)
	}
	if len(names) == 0 {
		return model.Hospital{}, false
	}
	sort.Strings(names)
	for _, h := range db.Data.Hospitals {
		if h.Name == names[0] {
			return h, true
		}
	}
	return model.Hospital{}, false
}

// ---------- stock ----------

// Stock returns the stock of a centre, sorted by group.
func (db *DB) Stock(hospitalID string) []model.StockItem {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.StockItem, 0, 8)
	for _, item := range db.Data.Stock {
		if hospitalID != "" && item.HospitalID != hospitalID {
			continue
		}
		if h, ok := db.Data.Hospitals[item.HospitalID]; ok {
			item.Hospital = h.Name
		}
		item.LowLevel = item.Units <= 3
		out = append(out, item)
	}
	order := map[string]int{"O-": 0, "O+": 1, "A-": 2, "A+": 3, "B-": 4, "B+": 5, "AB-": 6, "AB+": 7}
	sort.Slice(out, func(i, j int) bool {
		if out[i].HospitalID != out[j].HospitalID {
			return out[i].HospitalID < out[j].HospitalID
		}
		return order[out[i].BloodGroup+out[i].Rh] < order[out[j].BloodGroup+out[j].Rh]
	})
	return out
}

// SetStock sets the absolute number of units of one group.
func (db *DB) SetStock(hospitalID, group, rh string, units int) (model.StockItem, error) {
	if units < 0 {
		units = 0
	}
	db.mu.Lock()
	defer db.mu.Unlock()
	key := StockKey(hospitalID, group, rh)
	item, ok := db.Data.Stock[key]
	if !ok {
		item = model.StockItem{HospitalID: hospitalID, BloodGroup: group, Rh: rh}
	}
	item.Units = units
	item.UpdatedAt = nowUTC()
	item.LowLevel = units <= 3
	db.Data.Stock[key] = item
	if h, ok := db.Data.Hospitals[hospitalID]; ok {
		item.Hospital = h.Name
	}
	return item, db.saveLocked()
}

// AdjustStock applies a positive or negative delta and never goes below zero.
func (db *DB) AdjustStock(hospitalID, group, rh string, delta int) (model.StockItem, error) {
	item := db.StockOf(hospitalID, group, rh)
	return db.SetStock(hospitalID, group, rh, item.Units+delta)
}

// StockOf reads one stock row.
func (db *DB) StockOf(hospitalID, group, rh string) model.StockItem {
	db.mu.RLock()
	defer db.mu.RUnlock()
	item, ok := db.Data.Stock[StockKey(hospitalID, group, rh)]
	if !ok {
		item = model.StockItem{HospitalID: hospitalID, BloodGroup: group, Rh: rh}
	}
	return item
}

// ---------- QR codes & subscriptions ----------

// EnsureQR returns the active QR token of a centre, creating it when missing.
func (db *DB) EnsureQR(hospitalID string) (string, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	h, ok := db.Data.Hospitals[hospitalID]
	if !ok {
		return "", ErrNotFound
	}
	if h.QRToken != "" {
		if _, ok := db.Data.QRCodes[h.QRToken]; ok {
			return h.QRToken, nil
		}
	}
	db.Data.QRSequence++
	token := QRValue(db.Data.QRSequence)
	h.QRToken = token
	db.Data.Hospitals[hospitalID] = h
	db.Data.QRCodes[token] = hospitalID
	return token, db.saveLocked()
}

// RotateQR revokes the previous token and issues a new one.
func (db *DB) RotateQR(hospitalID string) (string, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	h, ok := db.Data.Hospitals[hospitalID]
	if !ok {
		return "", ErrNotFound
	}
	delete(db.Data.QRCodes, h.QRToken)
	db.Data.QRSequence++
	token := QRValue(db.Data.QRSequence)
	h.QRToken = token
	db.Data.Hospitals[hospitalID] = h
	db.Data.QRCodes[token] = hospitalID
	return token, db.saveLocked()
}

// HospitalByQR resolves a scanned code.
func (db *DB) HospitalByQR(token string) (model.Hospital, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	id, ok := db.Data.QRCodes[token]
	if !ok {
		return model.Hospital{}, false
	}
	h, ok := db.Data.Hospitals[id]
	return h, ok
}

// Subscribe adds a donor or guardian to a centre (idempotent).
func (db *DB) Subscribe(userID, hospitalID string) (model.Subscription, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Hospitals[hospitalID]; !ok {
		return model.Subscription{}, ErrNotFound
	}
	for _, s := range db.Data.Subs {
		if s.UserID == userID && s.HospitalID == hospitalID {
			if h, ok := db.Data.Hospitals[s.HospitalID]; ok {
				s.Hospital = h.Name
			}
			return s, nil
		}
	}
	s := model.Subscription{ID: auth.NewID("sub_"), UserID: userID, HospitalID: hospitalID, CreatedAt: nowUTC()}
	db.Data.Subs[s.ID] = s
	if h, ok := db.Data.Hospitals[hospitalID]; ok {
		s.Hospital = h.Name
	}
	return s, db.saveLocked()
}

// SubscriptionsOf lists the centres followed by a user.
func (db *DB) SubscriptionsOf(userID string) []model.Subscription {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Subscription, 0)
	for _, s := range db.Data.Subs {
		if s.UserID != userID {
			continue
		}
		if h, ok := db.Data.Hospitals[s.HospitalID]; ok {
			s.Hospital = h.Name
		}
		out = append(out, s)
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.Before(out[j].CreatedAt) })
	return out
}

// SubscriptionsOfHospital lists the followers of a centre.
func (db *DB) SubscriptionsOfHospital(hospitalID string) []model.Subscription {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.Subscription, 0)
	for _, s := range db.Data.Subs {
		if s.HospitalID == hospitalID {
			out = append(out, s)
		}
	}
	return out
}

// Unsubscribe removes a subscription.
func (db *DB) Unsubscribe(userID, hospitalID string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	for id, s := range db.Data.Subs {
		if s.UserID == userID && s.HospitalID == hospitalID {
			delete(db.Data.Subs, id)
		}
	}
	return db.saveLocked()
}
