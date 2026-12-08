// Package model contains the domain types exchanged between the store and the
// TCP API. They are intentionally plain structs with JSON tags so the same
// shape is used for persistence and for the wire protocol.
package model

import "time"

// Roles handled by the platform. The v2 model has exactly two actors: a client
// (a potential donor who subscribes to hospitals and proposes donations or
// collections) and a hospital account. See docs/modifications-v2.md (D1).
const (
	RoleClient   = "client"
	RoleHospital = "hospital"

	StatusPending  = "pending"
	StatusActive   = "active"
	StatusRejected = "rejected"
	StatusBlocked  = "blocked"
)

// Proposal kinds and statuses (D2). A client proposes; a hospital decides.
const (
	ProposalDonation = "donation"
	ProposalCampaign = "campaign"

	ProposalPending   = "pending"
	ProposalAccepted  = "accepted"
	ProposalRefused   = "refused"
	ProposalCancelled = "cancelled"
)

// User is an account. Hospital staff accounts also have a row in HospitalStaff.
type User struct {
	ID        string    `json:"id"`
	Phone     string    `json:"phone"`
	Role      string    `json:"role"`
	FullName  string    `json:"full_name"`
	Status    string    `json:"status"`
	CreatedAt time.Time `json:"created_at"`
}

// DonorProfile holds the medical and location data of a donor.
type DonorProfile struct {
	UserID         string     `json:"user_id"`
	BloodGroup     string     `json:"blood_group"`
	Rh             string     `json:"rh"`
	BirthDate      *time.Time `json:"birth_date,omitempty"`
	WeightKg       float64    `json:"weight_kg,omitempty"`
	City           string     `json:"city,omitempty"`
	Lat            float64    `json:"lat"`
	Lng            float64    `json:"lng"`
	Available      bool       `json:"available"`
	LastDonationAt *time.Time `json:"last_donation_at,omitempty"`
	EligibleAt     *time.Time `json:"eligible_at,omitempty"`
	AnalysesLocked bool       `json:"analyses_locked"`
	// AnalysesHash porte « sel:empreinte » (PBKDF2), jamais le mot de passe.
	AnalysesHash    string `json:"-"`
	TotalDonations  int    `json:"total_donations"`
	Phone           string `json:"phone,omitempty"`
	FullName        string `json:"full_name,omitempty"`
	ValidatedByQR   bool   `json:"validated_by_qr"`
	PreferredCenter string `json:"preferred_center,omitempty"`
}

// Hospital is a validated health facility.
type Hospital struct {
	ID          string   `json:"id"`
	Name        string   `json:"name"`
	City        string   `json:"city"`
	Address     string   `json:"address"`
	Phone       string   `json:"phone"`
	Lat         float64  `json:"lat"`
	Lng         float64  `json:"lng"`
	Description string   `json:"description"`
	Specialties []string `json:"specialties"`
	Programs    []string `json:"programs"`
	OpenHours   string   `json:"open_hours"`
	Validated   bool     `json:"validated"`
	QRToken     string   `json:"qr_token,omitempty"`
}

// HospitalStaff links a hospital account to a facility.
type HospitalStaff struct {
	UserID     string `json:"user_id"`
	HospitalID string `json:"hospital_id"`
	Position   string `json:"position"`
}

// StockItem is the number of blood units of a given group in a hospital.
type StockItem struct {
	HospitalID string    `json:"hospital_id"`
	Hospital   string    `json:"hospital,omitempty"`
	BloodGroup string    `json:"blood_group"`
	Rh         string    `json:"rh"`
	Units      int       `json:"units"`
	UpdatedAt  time.Time `json:"updated_at"`
	LowLevel   bool      `json:"low_level"` // units <= 3
}

// BloodRequest is an urgent or planned request for blood.
type BloodRequest struct {
	ID          string     `json:"id"`
	HospitalID  string     `json:"hospital_id"`
	Hospital    string     `json:"hospital,omitempty"`
	CreatedBy   string     `json:"created_by"`
	BloodGroup  string     `json:"blood_group"`
	Rh          string     `json:"rh"`
	Units       int        `json:"units"`
	Urgency     string     `json:"urgency"` // critical | urgent | planned
	Status      string     `json:"status"`  // searching | donor_found | fulfilled | cancelled | exhausted
	Note        string     `json:"note,omitempty"`
	RadiusKm    float64    `json:"radius_km"`
	Tier        int        `json:"tier"`
	Accepted    int        `json:"accepted"`
	PatientID   string     `json:"patient_id,omitempty"`
	PatientName string     `json:"patient_name,omitempty"`
	CreatedAt   time.Time  `json:"created_at"`
	UpdatedAt   time.Time  `json:"updated_at"`
	ClosedAt    *time.Time `json:"closed_at,omitempty"`
}

// AlertOffer is one donor solicited for one request at a given radius tier.
type AlertOffer struct {
	ID         string     `json:"id"`
	RequestID  string     `json:"request_id"`
	DonorID    string     `json:"donor_id"`
	Tier       int        `json:"tier"`
	RadiusKm   float64    `json:"radius_km"`
	Channel    string     `json:"channel"` // push | sms
	Status     string     `json:"status"`  // sent | accepted | declined | expired | cancelled
	SentAt     time.Time  `json:"sent_at"`
	RemindedAt *time.Time `json:"reminded_at,omitempty"`
	RespondAt  *time.Time `json:"responded_at,omitempty"`
}

// Appointment is a donation slot booked by a donor.
type Appointment struct {
	ID           string    `json:"id"`
	DonorID      string    `json:"donor_id"`
	DonorName    string    `json:"donor_name,omitempty"`
	HospitalID   string    `json:"hospital_id"`
	Hospital     string    `json:"hospital,omitempty"`
	ScheduledAt  time.Time `json:"scheduled_at"`
	Status       string    `json:"status"` // booked | checked_in | done | cancelled | no_show
	EarlyWarning bool      `json:"early_warning"`
	// Note porte le message du client au centre (colonne appointments.note) :
	// il est repris de la proposition acceptée quand le rendez-vous en découle.
	Note string `json:"note,omitempty"`
	// ProposalID relie le rendez-vous à la proposition qui l'a créé
	// (colonne appointments.proposal_id).
	ProposalID string    `json:"proposal_id,omitempty"`
	CreatedAt  time.Time `json:"created_at"`
}

// Donation records an actual gift of blood after the hospital validated it.
type Donation struct {
	ID          string    `json:"id"`
	DonorID     string    `json:"donor_id"`
	HospitalID  string    `json:"hospital_id"`
	DonatedAt   time.Time `json:"donated_at"`
	BloodGroup  string    `json:"blood_group"`
	Rh          string    `json:"rh"`
	Appointment string    `json:"appointment_id,omitempty"`
	Status      string    `json:"status"`
}

// TestResult groups the screening tests performed by the hospital.
type TestResult struct {
	ID         string    `json:"id"`
	DonationID string    `json:"donation_id"`
	DonorID    string    `json:"donor_id"`
	HospitalID string    `json:"hospital_id"`
	HIV        string    `json:"hiv"`
	HepatitisB string    `json:"hepatitis_b"`
	HepatitisC string    `json:"hepatitis_c"`
	Syphilis   string    `json:"syphilis"`
	Malaria    string    `json:"malaria"`
	Hemoglobin float64   `json:"hemoglobin"`
	Notes      string    `json:"notes,omitempty"`
	CreatedAt  time.Time `json:"created_at"`
}

// Proposal is a client's initiative addressed to a hospital: offering a blood
// donation or suggesting a collection campaign. Nothing is scheduled until the
// hospital decides (D2).
type Proposal struct {
	ID          string `json:"id"`
	ClientID    string `json:"client_id"`
	ClientName  string `json:"client_name,omitempty"`
	ClientPhone string `json:"client_phone,omitempty"`
	HospitalID  string `json:"hospital_id"`
	Hospital    string `json:"hospital,omitempty"`
	Kind        string `json:"kind"` // donation | campaign
	Status      string `json:"status"`

	// Formulaire, selon le type de proposition.
	BloodGroup   string     `json:"blood_group,omitempty"`
	Rh           string     `json:"rh,omitempty"`
	PreferredAt  *time.Time `json:"preferred_at,omitempty"`
	SlotHint     string     `json:"slot_hint,omitempty"`
	Zone         string     `json:"zone,omitempty"`
	Participants int        `json:"participants,omitempty"`
	Message      string     `json:"message,omitempty"`

	// Décision de l'hôpital.
	DecisionNote string     `json:"decision_note,omitempty"`
	DecidedBy    string     `json:"decided_by,omitempty"`
	DecidedAt    *time.Time `json:"decided_at,omitempty"`

	// Objets créés par l'acceptation.
	AppointmentID string `json:"appointment_id,omitempty"`
	CampaignID    string `json:"campaign_id,omitempty"`

	CreatedAt time.Time `json:"created_at"`
}

// Campaign is a screening or public-health campaign published by a hospital.
type Campaign struct {
	ID            string    `json:"id"`
	HospitalID    string    `json:"hospital_id"`
	Hospital      string    `json:"hospital,omitempty"`
	Title         string    `json:"title"`
	Theme         string    `json:"theme"`
	Audience      []string  `json:"audience"` // infants, children, adults, pregnant, all
	Description   string    `json:"description"`
	Location      string    `json:"location"`
	StartsAt      time.Time `json:"starts_at"`
	EndsAt        time.Time `json:"ends_at"`
	FreeScreening bool      `json:"free_screening"`
	ImageURL      string    `json:"image_url,omitempty"`
	// ProposalID renseigne la proposition de collecte acceptée à l'origine de
	// la campagne (colonne campaigns.proposal_id), vide pour une campagne
	// créée directement par le centre.
	ProposalID string    `json:"proposal_id,omitempty"`
	CreatedAt  time.Time `json:"created_at"`
}

// QuizTheme / Question / Option describe the health quiz content.
type QuizTheme struct {
	ID          string `json:"id"`
	Title       string `json:"title"`
	Description string `json:"description"`
}

type QuizQuestion struct {
	ID          string       `json:"id"`
	ThemeID     string       `json:"theme_id"`
	Prompt      string       `json:"prompt"`
	Explanation string       `json:"explanation"`
	Position    int          `json:"position"`
	Options     []QuizOption `json:"options"`
}

type QuizOption struct {
	ID         string `json:"id"`
	QuestionID string `json:"question_id"`
	Label      string `json:"label"`
	Position   int    `json:"position"`
}

type QuizSubmission struct {
	QuestionID string `json:"question_id"`
	OptionID   string `json:"option_id"`
}

type QuizResultLine struct {
	QuestionID    string `json:"question_id"`
	Correct       bool   `json:"correct"`
	CorrectOption string `json:"correct_option"`
	YourOption    string `json:"your_option"`
	Explanation   string `json:"explanation"`
}

type QuizAttempt struct {
	ID        string           `json:"id"`
	UserID    string           `json:"user_id"`
	ThemeID   string           `json:"theme_id"`
	Theme     string           `json:"theme,omitempty"`
	Score     int              `json:"score"`
	Total     int              `json:"total"`
	Passed    bool             `json:"passed"`
	Lines     []QuizResultLine `json:"lines,omitempty"`
	CreatedAt time.Time        `json:"created_at"`
}

// Training is a short course made of lessons, ending with an attestation.
type Training struct {
	ID          string   `json:"id"`
	Title       string   `json:"title"`
	Theme       string   `json:"theme"`
	Description string   `json:"description"`
	Published   bool     `json:"published"`
	Lessons     []Lesson `json:"lessons,omitempty"`
	Completed   bool     `json:"completed,omitempty"`
}

type Lesson struct {
	ID         string `json:"id"`
	TrainingID string `json:"training_id"`
	Title      string `json:"title"`
	Body       string `json:"body"`
	ImageURL   string `json:"image_url,omitempty"`
	Position   int    `json:"position"`
}

type Attestation struct {
	ID         string    `json:"id"`
	UserID     string    `json:"user_id"`
	TrainingID string    `json:"training_id"`
	Training   string    `json:"training,omitempty"`
	Reference  string    `json:"reference"`
	IssuedAt   time.Time `json:"issued_at"`
}

// EpidemicAlert is collected from an official source and validated by staff
// before being broadcast to the population of a zone.
type EpidemicAlert struct {
	ID          string     `json:"id"`
	Disease     string     `json:"disease"`
	Zone        string     `json:"zone"`
	Level       string     `json:"level"` // info | warning | emergency
	Title       string     `json:"title"`
	Body        string     `json:"body"`
	ImageURL    string     `json:"image_url,omitempty"`
	SourceName  string     `json:"source_name"`
	SourceURL   string     `json:"source_url"`
	Status      string     `json:"status"` // pending | published | rejected
	PublishedAt *time.Time `json:"published_at,omitempty"`
	ValidatedBy string     `json:"validated_by,omitempty"`
	CreatedAt   time.Time  `json:"created_at"`
}

// Child is a mother-and-child module record, always attached to a guardian.
type Child struct {
	ID         string    `json:"id"`
	GuardianID string    `json:"guardian_id"`
	FullName   string    `json:"full_name"`
	BirthDate  time.Time `json:"birth_date"`
	Sex        string    `json:"sex"`
	CreatedAt  time.Time `json:"created_at"`
}

type Vaccination struct {
	ID             string     `json:"id"`
	ChildID        string     `json:"child_id"`
	ChildName      string     `json:"child_name,omitempty"`
	HospitalID     string     `json:"hospital_id"`
	Hospital       string     `json:"hospital,omitempty"`
	Vaccine        string     `json:"vaccine"`
	DoseNumber     int        `json:"dose_number"`
	AdministeredAt time.Time  `json:"administered_at"`
	NextDueAt      *time.Time `json:"next_due_at,omitempty"`
	Notes          string     `json:"notes,omitempty"`
}

type Reminder struct {
	ID      string     `json:"id"`
	UserID  string     `json:"user_id"`
	ChildID string     `json:"child_id,omitempty"`
	Kind    string     `json:"kind"`
	Message string     `json:"message"`
	DueAt   time.Time  `json:"due_at"`
	Status  string     `json:"status"`
	SentAt  *time.Time `json:"sent_at,omitempty"`
}

// Notification is an in-app notification, also mirrored to push/SMS.
type Notification struct {
	ID        string    `json:"id"`
	UserID    string    `json:"user_id"`
	Kind      string    `json:"kind"`
	Title     string    `json:"title"`
	Body      string    `json:"body"`
	Read      bool      `json:"read"`
	CreatedAt time.Time `json:"created_at"`
}

// Subscription links a donor (or a guardian) to a hospital through its QR code.
type Subscription struct {
	ID         string    `json:"id"`
	UserID     string    `json:"user_id"`
	HospitalID string    `json:"hospital_id"`
	Hospital   string    `json:"hospital,omitempty"`
	CreatedAt  time.Time `json:"created_at"`
}

// Session is a bearer token obtained after the SMS code check.
type Session struct {
	Token     string    `json:"token"`
	UserID    string    `json:"user_id"`
	CreatedAt time.Time `json:"created_at"`
	ExpiresAt time.Time `json:"expires_at"`
}

// Coord is a geographic point.
type Coord struct {
	Lat float64 `json:"lat"`
	Lng float64 `json:"lng"`
}
