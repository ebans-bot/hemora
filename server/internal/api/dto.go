// Package api contains the payloads exchanged inside protocol envelopes.
// Request types are in the form "verb_noun"; see docs/protocole.md for the
// complete contract and the permission required by each message.
package api

import (
	"time"

	"hemora/server/internal/model"
)

// ---------- authentication & profile ----------

type AuthRequestCode struct {
	Phone    string `json:"phone"`
	Role     string `json:"role"`
	FullName string `json:"full_name,omitempty"`
}

type AuthRequestCodeResult struct {
	Sent          bool   `json:"sent"`
	DevCode       string `json:"dev_code,omitempty"` // only when DEV_MODE=true
	ExpiresIn     int    `json:"expires_in_seconds"`
	ExistingUser  bool   `json:"existing_user"`
	AccountStatus string `json:"account_status,omitempty"`
}

type AuthVerifyCode struct {
	Phone      string  `json:"phone"`
	Code       string  `json:"code"`
	Role       string  `json:"role,omitempty"`
	FullName   string  `json:"full_name,omitempty"`
	City       string  `json:"city,omitempty"`
	BloodGroup string  `json:"blood_group,omitempty"`
	Rh         string  `json:"rh,omitempty"`
	Lat        float64 `json:"lat,omitempty"`
	Lng        float64 `json:"lng,omitempty"`
}

type AuthResult struct {
	Token    string              `json:"token"`
	User     model.User          `json:"user"`
	Donor    *model.DonorProfile `json:"donor,omitempty"`
	Hospital *model.Hospital     `json:"hospital,omitempty"`
}

type AuthToken struct {
	Token string `json:"token"`
}

type Empty struct{}

type ProfileResult struct {
	User          model.User           `json:"user"`
	Donor         *model.DonorProfile  `json:"donor,omitempty"`
	Hospital      *model.Hospital      `json:"hospital,omitempty"`
	Subscriptions []model.Subscription `json:"subscriptions"`
	Children      []model.Child        `json:"children,omitempty"`
	Attestations  []model.Attestation  `json:"attestations,omitempty"`
}

type ProfileUpdate struct {
	FullName   string     `json:"full_name"`
	City       string     `json:"city"`
	BloodGroup string     `json:"blood_group"`
	Rh         string     `json:"rh"`
	Lat        float64    `json:"lat"`
	Lng        float64    `json:"lng"`
	BirthDate  *time.Time `json:"birth_date,omitempty"`
	WeightKg   float64    `json:"weight_kg,omitempty"`
	// PreferredCenter vide efface le centre préféré (d'où le pointeur).
	PreferredCenter *string `json:"preferred_center,omitempty"`
}

type AvailabilityUpdate struct {
	Available bool `json:"available"`
}

type LocationUpdate struct {
	Lat  float64 `json:"lat"`
	Lng  float64 `json:"lng"`
	City string  `json:"city,omitempty"`
}

// ---------- hospitals & stock ----------

type HospitalList struct {
	ValidatedOnly bool `json:"validated_only"`
}

type HospitalUpdate struct {
	Description string   `json:"description"`
	Address     string   `json:"address"`
	Phone       string   `json:"phone"`
	OpenHours   string   `json:"open_hours"`
	Specialties []string `json:"specialties"`
	Programs    []string `json:"programs"`
	Lat         float64  `json:"lat"`
	Lng         float64  `json:"lng"`
}

type HospitalResult struct {
	Hospital model.Hospital `json:"hospital"`
	Staff    bool           `json:"staff"`
}

type StockList struct {
	HospitalID string `json:"hospital_id,omitempty"`
}

type StockUpdate struct {
	BloodGroup string `json:"blood_group"`
	Rh         string `json:"rh"`
	Units      int    `json:"units"`
}

type StockResult struct {
	Items []model.StockItem `json:"items"`
}

// ---------- blood requests & alerts ----------

type RequestCreate struct {
	HospitalID  string  `json:"hospital_id,omitempty"`
	BloodGroup  string  `json:"blood_group"`
	Rh          string  `json:"rh"`
	Units       int     `json:"units"`
	Urgency     string  `json:"urgency"`
	Note        string  `json:"note,omitempty"`
	PatientName string  `json:"patient_name,omitempty"`
	// PatientID rattache la demande à un compte client (facultatif).
	PatientID   string  `json:"patient_id,omitempty"`
	Lat         float64 `json:"lat,omitempty"`
	Lng         float64 `json:"lng,omitempty"`
}

type RequestList struct {
	Scope string `json:"scope"` // mine | hospital | open
}

type RequestGet struct {
	ID string `json:"id"`
}

type RequestResult struct {
	Request model.BloodRequest `json:"request"`
	Offers  []OfferView        `json:"offers,omitempty"`
}

type OfferView struct {
	Offer      model.AlertOffer    `json:"offer"`
	Request    model.BloodRequest  `json:"request"`
	Hospital   model.Hospital      `json:"hospital"`
	Donor      *model.DonorProfile `json:"donor,omitempty"`
	DistanceKm float64             `json:"distance_km"`
}

type AlertList struct {
	OnlyPending bool `json:"only_pending"`
}

type AlertResponse struct {
	OfferID string `json:"offer_id"`
	Accept  bool   `json:"accept"`
}

type AlertResponseResult struct {
	Offer   model.AlertOffer   `json:"offer"`
	Request model.BloodRequest `json:"request"`
	Message string             `json:"message"`
}

type RequestClose struct {
	ID     string `json:"id"`
	Status string `json:"status"` // cancelled | fulfilled
}

// ---------- appointments & donations ----------

type AppointmentCreate struct {
	HospitalID  string    `json:"hospital_id"`
	ScheduledAt time.Time `json:"scheduled_at"`
	Note        string    `json:"note,omitempty"`
}

type AppointmentResult struct {
	Appointment  model.Appointment `json:"appointment"`
	EarlyWarning bool              `json:"early_warning"`
	Message      string            `json:"message,omitempty"`
}

type AppointmentList struct {
	Scope string `json:"scope"` // mine | hospital
}

type AppointmentStatus struct {
	ID     string `json:"id"`
	Status string `json:"status"`
}

type DonationRecord struct {
	DonorID       string     `json:"donor_id"`
	AppointmentID string     `json:"appointment_id,omitempty"`
	BloodGroup    string     `json:"blood_group"`
	Rh            string     `json:"rh"`
	DonatedAt     *time.Time `json:"donated_at,omitempty"`
}

type ResultSubmit struct {
	DonationID string  `json:"donation_id"`
	DonorID    string  `json:"donor_id"`
	HIV        string  `json:"hiv"`
	HepatitisB string  `json:"hepatitis_b"`
	HepatitisC string  `json:"hepatitis_c"`
	Syphilis   string  `json:"syphilis"`
	Malaria    string  `json:"malaria"`
	Hemoglobin float64 `json:"hemoglobin"`
	Notes      string  `json:"notes,omitempty"`
}

type ResultsGet struct {
	Password string `json:"password,omitempty"`
}

type ResultsResult struct {
	Locked   bool               `json:"locked"`
	Unlocked bool               `json:"unlocked"`
	Warning  string             `json:"warning,omitempty"`
	Results  []model.TestResult `json:"results"`
}

type AnalysesPassword struct {
	Password string `json:"password"`
}

// ---------- subscriptions & QR ----------

type QRSubscribe struct {
	Token string `json:"token"`
}

type SubscriptionResult struct {
	Subscription model.Subscription `json:"subscription"`
	Hospital     model.Hospital     `json:"hospital"`
}

type SubscriptionRemove struct {
	HospitalID string `json:"hospital_id"`
}

type StaffSubscribers struct{}

type SubscribersResult struct {
	Donors []model.DonorProfile `json:"donors"`
}

type QRResult struct {
	Token      string `json:"token"`
	HospitalID string `json:"hospital_id"`
}

type QRSubscribeResult struct {
	OK       bool           `json:"ok"`
	Hospital model.Hospital `json:"hospital,omitempty"`
}

// ---------- campaigns ----------

type CampaignCreate struct {
	Title         string    `json:"title"`
	Theme         string    `json:"theme"`
	Audience      []string  `json:"audience"`
	Description   string    `json:"description"`
	Location      string    `json:"location"`
	StartsAt      time.Time `json:"starts_at"`
	EndsAt        time.Time `json:"ends_at"`
	FreeScreening bool      `json:"free_screening"`
	ImageURL      string    `json:"image_url,omitempty"`
}

type CampaignList struct {
	HospitalID string `json:"hospital_id,omitempty"`
	Theme      string `json:"theme,omitempty"`
	Audience   string `json:"audience,omitempty"`
}

// ---------- quiz & trainings ----------

type QuizGet struct {
	ThemeID string `json:"theme_id"`
}

type QuizQuestionsResult struct {
	Theme     model.QuizTheme      `json:"theme"`
	Questions []model.QuizQuestion `json:"questions"`
}

type QuizSubmit struct {
	ThemeID string                 `json:"theme_id"`
	Answers []model.QuizSubmission `json:"answers"`
}

type TrainingGet struct {
	ID string `json:"id"`
}

type TrainingComplete struct {
	ID string `json:"id"`
}

// QuizThemeCreate publie un quiz (carte D6, « Contenu & épidémies »). La clé de
// correction reste sur le serveur : les clients ne reçoivent que les
// propositions.
type QuizThemeCreate struct {
	Title       string               `json:"title"`
	Description string               `json:"description,omitempty"`
	Questions   []QuizQuestionCreate `json:"questions"`
}

type QuizQuestionCreate struct {
	Prompt       string   `json:"prompt"`
	Explanation  string   `json:"explanation,omitempty"`
	Options      []string `json:"options"`
	CorrectIndex int      `json:"correct_index"`
}

// TrainingCreate publie une formation et ses leçons, dans l'ordre reçu.
type TrainingCreate struct {
	Title       string         `json:"title"`
	Theme       string         `json:"theme,omitempty"`
	Description string         `json:"description,omitempty"`
	Lessons     []LessonCreate `json:"lessons"`
}

type LessonCreate struct {
	Title    string `json:"title"`
	Body     string `json:"body"`
	ImageURL string `json:"image_url,omitempty"`
}

// ---------- epidemic alerts ----------

type EpidemicList struct {
	Status string `json:"status,omitempty"`
	Zone   string `json:"zone,omitempty"`
}

type EpidemicValidate struct {
	ID      string `json:"id"`
	Publish bool   `json:"publish"`
}

type EpidemicResult struct {
	Alerts []model.EpidemicAlert `json:"alerts"`
}

// ---------- propositions (D2) ----------

// ProposalCreate est le formulaire rempli par le client. Le type détermine les
// champs utiles : `donation` (groupe, date, créneau) ou `campaign` (zone,
// participants, date).
type ProposalCreate struct {
	HospitalID   string     `json:"hospital_id"`
	Kind         string     `json:"kind"` // donation | campaign
	BloodGroup   string     `json:"blood_group,omitempty"`
	Rh           string     `json:"rh,omitempty"`
	PreferredAt  *time.Time `json:"preferred_at,omitempty"`
	SlotHint     string     `json:"slot_hint,omitempty"`
	Zone         string     `json:"zone,omitempty"`
	Participants int        `json:"participants,omitempty"`
	Message      string     `json:"message,omitempty"`
}

type ProposalList struct {
	Status string `json:"status,omitempty"`
}

type ProposalDecide struct {
	ID            string     `json:"id"`
	Accept        bool       `json:"accept"`
	Note          string     `json:"note,omitempty"`
	ScheduledAt   *time.Time `json:"scheduled_at,omitempty"`   // don accepté : créneau fixé
	CampaignTitle string     `json:"campaign_title,omitempty"` // collecte acceptée
}

type ProposalCancel struct {
	ID string `json:"id"`
}

type ProposalResult struct {
	Proposal  model.Proposal   `json:"proposal"`
	Proposals []model.Proposal `json:"proposals,omitempty"`
}

// ---------- notifications ----------

type NotificationList struct {
	UnreadOnly bool `json:"unread_only"`
}

type NotificationRead struct {
	ID string `json:"id"`
}

// ---------- mother & child ----------

type ChildCreate struct {
	FullName  string    `json:"full_name"`
	BirthDate time.Time `json:"birth_date"`
	Sex       string    `json:"sex"`
	Consent   bool      `json:"consent"`
}

type ChildList struct {
	ChildID string `json:"child_id,omitempty"`
}

type VaccinationAdd struct {
	ChildID        string     `json:"child_id"`
	Vaccine        string     `json:"vaccine"`
	DoseNumber     int        `json:"dose_number"`
	AdministeredAt *time.Time `json:"administered_at,omitempty"`
	NextDueAt      *time.Time `json:"next_due_at,omitempty"`
	Notes          string     `json:"notes,omitempty"`
}

type VaccinationList struct {
	ChildID string `json:"child_id,omitempty"`
}

type VaccinationResult struct {
	Child        model.Child         `json:"child"`
	Vaccinations []model.Vaccination `json:"vaccinations"`
	Reminders    []model.Reminder    `json:"reminders,omitempty"`
}

type ReminderDone struct {
	ID string `json:"id"`
}

// ---------- staff ----------

type AccountValidation struct {
	Phone      string `json:"phone"`
	Active     bool   `json:"active"`
	HospitalID string `json:"hospital_id,omitempty"`
	Position   string `json:"position,omitempty"`
}

type AccountValidationResult struct {
	User model.User `json:"user"`
}

// ---------- dev ----------

type DevOutbox struct {
	Limit int `json:"limit"`
}

type DevOutboxResult struct {
	Messages any            `json:"messages"`
	Stats    map[string]int `json:"stats"`
	Online   int            `json:"online"`
}

// ---------- server events ----------

type EventOffer struct {
	Offer      model.AlertOffer   `json:"offer"`
	Request    model.BloodRequest `json:"request"`
	Hospital   model.Hospital     `json:"hospital"`
	DistanceKm float64            `json:"distance_km"`
}

type EventAlertCancelled struct {
	RequestID string `json:"request_id"`
	Reason    string `json:"reason"`
}

type EventRequestStatus struct {
	Request model.BloodRequest `json:"request"`
	Reason  string             `json:"reason,omitempty"`
}

type EventStock struct {
	Item model.StockItem `json:"item"`
}

type EventProposal struct {
	Proposal model.Proposal `json:"proposal"`
	Reason   string         `json:"reason,omitempty"`
}

type EventNotification struct {
	Notification model.Notification `json:"notification"`
}

type EventEpidemic struct {
	Alert model.EpidemicAlert `json:"alert"`
}
