// Package store is the persistence layer of Hémora.
//
// The school version ships with an embedded JSON store: the whole dataset is
// kept in memory and atomically flushed to disk after each write. It has no
// external dependency, which makes the demo runnable anywhere. The relational
// schema targeted for production is documented in docs/schema.sql; every
// method below maps to one SQL query described in docs/protocol.md.
package store

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"sync"
	"time"

	"hemora/server/internal/model"
)

// Domain errors shared by handlers.
var (
	ErrNotFound = errors.New("ressource introuvable")
	ErrConflict = errors.New("conflit de données")
)

// DB is a concurrency-safe store. The domain lives in memory; persistence is
// either a JSON file (tests, offline demo) or MySQL (production, school demo).
type DB struct {
	mu        sync.RWMutex
	path      string
	sqlDB     *sql.DB
	stateHash [32]byte
	Data      *Data
}

// Data is the whole dataset. Maps are keyed by primary key.
type Data struct {
	SavedAt time.Time `json:"saved_at"`

	Users        map[string]model.User         `json:"users"`
	UsersByPhone map[string]string             `json:"users_by_phone"`
	Donors       map[string]model.DonorProfile `json:"donor_profiles"`
	Sessions     map[string]model.Session      `json:"sessions"`

	Hospitals map[string]model.Hospital      `json:"hospitals"`
	Staff     map[string]model.HospitalStaff `json:"hospital_staff"`
	Stock     map[string]model.StockItem     `json:"blood_stock"`
	QRCodes   map[string]string              `json:"qr_codes"` // token -> hospital id
	Subs      map[string]model.Subscription  `json:"subscriptions"`

	Requests     map[string]model.BloodRequest `json:"blood_requests"`
	Offers       map[string]model.AlertOffer   `json:"alerts"`
	Appointments map[string]model.Appointment  `json:"appointments"`
	Donations    map[string]model.Donation     `json:"donations"`
	Results      map[string]model.TestResult   `json:"test_results"`

	Proposals map[string]model.Proposal `json:"proposals"`

	Campaigns map[string]model.Campaign `json:"campaigns"`

	QuizThemes    map[string]model.QuizTheme    `json:"quiz_themes"`
	QuizQuestions map[string]model.QuizQuestion `json:"quiz_questions"`
	QuizCorrect   map[string]string             `json:"quiz_correct"` // question id -> option id
	QuizAttempts  map[string]model.QuizAttempt  `json:"quiz_attempts"`

	Trainings    map[string]model.Training    `json:"trainings"`
	Lessons      map[string]model.Lesson      `json:"lessons"`
	Attestations map[string]model.Attestation `json:"attestations"`

	Epidemics map[string]model.EpidemicAlert `json:"epidemic_alerts"`

	Children     map[string]model.Child       `json:"children"`
	Vaccinations map[string]model.Vaccination `json:"vaccinations"`
	Reminders    map[string]model.Reminder    `json:"reminders"`

	Notifications map[string]model.Notification `json:"notifications"`

	QRSequence int `json:"qr_sequence"`
}

func newData() *Data {
	return &Data{
		Users: map[string]model.User{}, UsersByPhone: map[string]string{},
		Donors: map[string]model.DonorProfile{}, Sessions: map[string]model.Session{},
		Hospitals: map[string]model.Hospital{}, Staff: map[string]model.HospitalStaff{},
		Stock: map[string]model.StockItem{}, QRCodes: map[string]string{},
		Subs:     map[string]model.Subscription{},
		Requests: map[string]model.BloodRequest{}, Offers: map[string]model.AlertOffer{},
		Appointments: map[string]model.Appointment{}, Donations: map[string]model.Donation{},
		Results:    map[string]model.TestResult{},
		Proposals:  map[string]model.Proposal{},
		Campaigns:  map[string]model.Campaign{},
		QuizThemes: map[string]model.QuizTheme{}, QuizQuestions: map[string]model.QuizQuestion{},
		QuizCorrect: map[string]string{}, QuizAttempts: map[string]model.QuizAttempt{},
		Trainings: map[string]model.Training{}, Lessons: map[string]model.Lesson{},
		Attestations: map[string]model.Attestation{},
		Epidemics:    map[string]model.EpidemicAlert{},
		Children:     map[string]model.Child{}, Vaccinations: map[string]model.Vaccination{},
		Reminders:     map[string]model.Reminder{},
		Notifications: map[string]model.Notification{},
	}
}

// Open loads the database from path, creating it with the dataset selected by
// mode when the file is missing. An existing file is never re-seeded: the mode
// only applies to a brand new database.
func Open(path string, mode SeedMode) (*DB, error) {
	db := &DB{path: path}
	raw, err := os.ReadFile(path)
	switch {
	case err == nil:
		data := newData()
		if err := json.Unmarshal(raw, data); err != nil {
			return nil, fmt.Errorf("lecture de %s: %w", path, err)
		}
		db.Data = data
		db.normalise()
	case errors.Is(err, os.ErrNotExist):
		db.Data = newData()
		seed(db.Data, mode)
		if err := db.saveLocked(); err != nil {
			return nil, err
		}
	default:
		return nil, err
	}
	return db, nil
}

// NewMemory returns a demo-seeded, non-persistent database (tests and previews).
func NewMemory() *DB {
	return NewMemorySeed(SeedDemo)
}

// NewMemorySeed returns a non-persistent database filled with the given mode.
func NewMemorySeed(mode SeedMode) *DB {
	db := &DB{Data: newData()}
	seed(db.Data, mode)
	return db
}

// normalise guarantees every map is non-nil after loading an older file.
func (db *DB) normalise() {
	d := db.Data
	if d.Users == nil {
		d.Users = map[string]model.User{}
	}
	if d.UsersByPhone == nil {
		d.UsersByPhone = map[string]string{}
	}
	if d.Donors == nil {
		d.Donors = map[string]model.DonorProfile{}
	}
	if d.Sessions == nil {
		d.Sessions = map[string]model.Session{}
	}
	if d.Hospitals == nil {
		d.Hospitals = map[string]model.Hospital{}
	}
	if d.Staff == nil {
		d.Staff = map[string]model.HospitalStaff{}
	}
	if d.Stock == nil {
		d.Stock = map[string]model.StockItem{}
	}
	if d.QRCodes == nil {
		d.QRCodes = map[string]string{}
	}
	if d.Subs == nil {
		d.Subs = map[string]model.Subscription{}
	}
	if d.Requests == nil {
		d.Requests = map[string]model.BloodRequest{}
	}
	if d.Offers == nil {
		d.Offers = map[string]model.AlertOffer{}
	}
	if d.Appointments == nil {
		d.Appointments = map[string]model.Appointment{}
	}
	if d.Donations == nil {
		d.Donations = map[string]model.Donation{}
	}
	if d.Results == nil {
		d.Results = map[string]model.TestResult{}
	}
	if d.Proposals == nil {
		d.Proposals = map[string]model.Proposal{}
	}
	if d.Campaigns == nil {
		d.Campaigns = map[string]model.Campaign{}
	}
	if d.QuizThemes == nil {
		d.QuizThemes = map[string]model.QuizTheme{}
	}
	if d.QuizQuestions == nil {
		d.QuizQuestions = map[string]model.QuizQuestion{}
	}
	if d.QuizCorrect == nil {
		d.QuizCorrect = map[string]string{}
	}
	if d.QuizAttempts == nil {
		d.QuizAttempts = map[string]model.QuizAttempt{}
	}
	if d.Trainings == nil {
		d.Trainings = map[string]model.Training{}
	}
	if d.Lessons == nil {
		d.Lessons = map[string]model.Lesson{}
	}
	if d.Attestations == nil {
		d.Attestations = map[string]model.Attestation{}
	}
	if d.Epidemics == nil {
		d.Epidemics = map[string]model.EpidemicAlert{}
	}
	if d.Children == nil {
		d.Children = map[string]model.Child{}
	}
	if d.Vaccinations == nil {
		d.Vaccinations = map[string]model.Vaccination{}
	}
	if d.Reminders == nil {
		d.Reminders = map[string]model.Reminder{}
	}
	if d.Notifications == nil {
		d.Notifications = map[string]model.Notification{}
	}
}

// saveLocked persists the dataset. The caller must hold db.mu. With MySQL the
// whole state is written in one transaction; without it, the JSON file remains
// the fallback used by tests and the offline demo.
//
// SavedAt n'est renseigné que pour le fichier JSON : l'inclure dans l'état MySQL
// ferait changer l'empreinte à chaque écriture et annulerait le court-circuit
// des sauvegardes sans changement.
func (db *DB) saveLocked() error {
	if db.sqlDB != nil {
		return db.saveMySQLLocked()
	}
	if db.path == "" {
		return nil
	}
	db.Data.SavedAt = time.Now().UTC()
	payload, err := json.MarshalIndent(db.Data, "", "  ")
	if err != nil {
		return err
	}
	if err := os.MkdirAll(filepath.Dir(db.path), 0o755); err != nil {
		return err
	}
	tmp := db.path + ".tmp"
	if err := os.WriteFile(tmp, payload, 0o644); err != nil {
		return err
	}
	return os.Rename(tmp, db.path)
}

// Stats returns row counts per main table for the admin/health screen.
func (db *DB) Stats() map[string]int {
	db.mu.RLock()
	defer db.mu.RUnlock()
	return map[string]int{
		"users":           len(db.Data.Users),
		"donors":          len(db.Data.Donors),
		"hospitals":       len(db.Data.Hospitals),
		"requests":        len(db.Data.Requests),
		"offers":          len(db.Data.Offers),
		"appointments":    len(db.Data.Appointments),
		"proposals":       len(db.Data.Proposals),
		"campaigns":       len(db.Data.Campaigns),
		"epidemic_alerts": len(db.Data.Epidemics),
		"children":        len(db.Data.Children),
	}
}

// ---------- users & sessions ----------

func (db *DB) UserByID(id string) (model.User, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	u, ok := db.Data.Users[id]
	return u, ok
}

func (db *DB) UserByPhone(phone string) (model.User, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	id, ok := db.Data.UsersByPhone[phone]
	if !ok {
		return model.User{}, false
	}
	u, ok := db.Data.Users[id]
	return u, ok
}

// CreateUser inserts an account. The caller checks phone uniqueness first.
func (db *DB) CreateUser(u model.User) (model.User, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, exists := db.Data.UsersByPhone[u.Phone]; exists {
		return model.User{}, ErrConflict
	}
	if u.ID == "" {
		return model.User{}, errors.New("identifiant vide")
	}
	if u.CreatedAt.IsZero() {
		u.CreatedAt = time.Now().UTC()
	}
	db.Data.Users[u.ID] = u
	db.Data.UsersByPhone[u.Phone] = u.ID
	return u, db.saveLocked()
}

func (db *DB) UpdateUser(u model.User) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	if _, ok := db.Data.Users[u.ID]; !ok {
		return ErrNotFound
	}
	db.Data.Users[u.ID] = u
	return db.saveLocked()
}

func (db *DB) ListUsers(role string) []model.User {
	db.mu.RLock()
	defer db.mu.RUnlock()
	out := make([]model.User, 0, len(db.Data.Users))
	for _, u := range db.Data.Users {
		if role == "" || u.Role == role {
			out = append(out, u)
		}
	}
	sort.Slice(out, func(i, j int) bool { return out[i].CreatedAt.Before(out[j].CreatedAt) })
	return out
}

func (db *DB) CreateSession(userID string) (model.Session, error) {
	db.mu.Lock()
	defer db.mu.Unlock()
	token, err := randomToken()
	if err != nil {
		return model.Session{}, err
	}
	s := model.Session{Token: token, UserID: userID, CreatedAt: time.Now().UTC(), ExpiresAt: time.Now().UTC().Add(30 * 24 * time.Hour)}
	db.Data.Sessions[token] = s
	return s, db.saveLocked()
}

func (db *DB) SessionUser(token string) (model.User, bool) {
	db.mu.RLock()
	defer db.mu.RUnlock()
	s, ok := db.Data.Sessions[token]
	if !ok || time.Now().After(s.ExpiresAt) {
		return model.User{}, false
	}
	u, ok := db.Data.Users[s.UserID]
	return u, ok
}

func (db *DB) DeleteSession(token string) error {
	db.mu.Lock()
	defer db.mu.Unlock()
	delete(db.Data.Sessions, token)
	return db.saveLocked()
}

// ---------- generic helpers ----------

func pickAll[T any](m map[string]T) []T {
	out := make([]T, 0, len(m))
	for _, v := range m {
		out = append(out, v)
	}
	return out
}

func containsFold(list []string, s string) bool {
	for _, v := range list {
		if strings.EqualFold(v, s) {
			return true
		}
	}
	return false
}
