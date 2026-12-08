// Package engine implements the growing-radius alert engine and the periodic
// reminders (SMS fallback, appointments, vaccination).
package engine

import (
	"context"
	"fmt"
	"log/slog"
	"sort"
	"sync"
	"time"

	"hemora/server/internal/api"
	"hemora/server/internal/auth"
	"hemora/server/internal/geo"
	"hemora/server/internal/hub"
	"hemora/server/internal/model"
	"hemora/server/internal/notify"
	"hemora/server/internal/protocol"
	"hemora/server/internal/store"
)

// Config tunes the alert engine. The production values (10 km tiers, 10 min
// waits) are replaced by shorter ones during the demo through environment
// variables.
type Config struct {
	Tiers       []float64
	TierWait    time.Duration
	SMSAfter    time.Duration
	Appointment time.Duration // how long before a slot the reminder is sent
	Tick        time.Duration
}

func DefaultConfig() Config {
	return Config{
		Tiers:       []float64{5, 10, 20},
		TierWait:    10 * time.Minute,
		SMSAfter:    4 * time.Minute,
		Appointment: 24 * time.Hour,
		Tick:        5 * time.Second,
	}
}

type Engine struct {
	db      *store.DB
	hub     *hub.Hub
	channel notify.Channel
	cfg     Config
	log     *slog.Logger

	mu       sync.Mutex
	reminded map[string]time.Time
}

func New(db *store.DB, h *hub.Hub, channel notify.Channel, cfg Config, log *slog.Logger) *Engine {
	if len(cfg.Tiers) == 0 {
		cfg.Tiers = DefaultConfig().Tiers
	}
	if cfg.Tick <= 0 {
		cfg.Tick = 5 * time.Second
	}
	if log == nil {
		log = slog.Default()
	}
	return &Engine{db: db, hub: h, channel: channel, cfg: cfg, log: log, reminded: map[string]time.Time{}}
}

// Start runs the periodic loop until ctx is cancelled.
func (e *Engine) Start(ctx context.Context) {
	go func() {
		ticker := time.NewTicker(e.cfg.Tick)
		defer ticker.Stop()
		e.log.Info("moteur d'alerte démarré", "paliers_km", e.cfg.Tiers, "attente", e.cfg.TierWait.String())
		for {
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
				e.sweep(ctx)
			}
		}
	}()
}

func (e *Engine) sweep(ctx context.Context) {
	open := e.db.ListRequests("", "", "searching")
	for _, r := range open {
		if ctx.Err() != nil {
			return
		}
		e.advance(r)
	}
	e.remindPendingOffers()
	e.remindAppointments()
	e.remindVaccinations()
}

// advance pushes one request through its radius tiers.
func (e *Engine) advance(r model.BloodRequest) {
	offers := e.db.OffersByRequest(r.ID)
	if len(offers) == 0 {
		e.dispatch(r.ID, 0)
		return
	}
	pending := e.db.PendingOffers(r.ID)
	if len(pending) == 0 {
		// Everybody answered or expired: widen the search immediately.
		if r.Tier+1 < len(e.cfg.Tiers) {
			e.escalate(r)
		} else {
			e.exhaust(r)
		}
		return
	}
	sort.Slice(pending, func(i, j int) bool { return pending[i].SentAt.Before(pending[j].SentAt) })
	last := pending[len(pending)-1].SentAt
	if time.Since(last) >= e.cfg.TierWait {
		if r.Tier+1 < len(e.cfg.Tiers) {
			e.escalate(r)
		} else {
			e.exhaust(r)
		}
	}
}

func (e *Engine) dispatch(requestID string, tier int) {
	r, ok := e.db.Request(requestID)
	if !ok || r.Status != "searching" {
		return
	}
	if tier >= len(e.cfg.Tiers) {
		e.exhaust(r)
		return
	}
	h, _ := e.db.Hospital(r.HospitalID)
	radius := e.cfg.Tiers[tier]
	minRadius := 0.0
	if tier > 0 {
		minRadius = e.cfg.Tiers[tier-1]
	}
	now := time.Now()

	already := map[string]bool{}
	for _, o := range e.db.OffersByRequest(requestID) {
		already[o.DonorID] = true
	}

	selected := make([]model.DonorProfile, 0)
	for _, p := range e.db.ListDonors() {
		if already[p.UserID] || !p.Available {
			continue
		}
		if p.EligibleAt != nil && p.EligibleAt.After(now) {
			continue
		}
		if !geo.CanDonateTo(p.BloodGroup, p.Rh, r.BloodGroup, r.Rh) {
			continue
		}
		d := geo.DistanceKm(h.Lat, h.Lng, p.Lat, p.Lng)
		if d > radius || d <= minRadius {
			continue
		}
		selected = append(selected, p)
	}

	if len(selected) == 0 {
		if tier+1 < len(e.cfg.Tiers) {
			_, _, _ = e.db.EscalateRequest(requestID, tier+1, e.cfg.Tiers[tier+1])
			e.dispatch(requestID, tier+1)
			return
		}
		e.exhaust(r)
		return
	}

	offers := make([]model.AlertOffer, 0, len(selected))
	type target struct {
		profile  model.DonorProfile
		offer    model.AlertOffer
		distance float64
	}
	targets := make([]target, 0, len(selected))
	for _, p := range selected {
		d := geo.DistanceKm(h.Lat, h.Lng, p.Lat, p.Lng)
		o := model.AlertOffer{
			ID:        auth.NewID("alt_"),
			RequestID: requestID, DonorID: p.UserID, Tier: tier,
			RadiusKm: radius, Channel: "push", Status: "sent", SentAt: now,
		}
		offers = append(offers, o)
		targets = append(targets, target{profile: p, offer: o, distance: d})
	}
	if err := e.db.CreateOffers(offers); err != nil {
		e.log.Error("création des offres", "err", err)
		return
	}
	_ = e.db.SetRequestTier(requestID, tier, radius)
	for _, t := range targets {
		e.notify(t.profile.UserID, "alert", fmt.Sprintf("Besoin urgent %s%s", r.BloodGroup, r.Rh),
			fmt.Sprintf("%s recherche %d poche(s). Vous êtes à %.1f km.", h.Name, r.Units, t.distance))
		e.hub.SendUser(t.profile.UserID, protocol.NewEvent("alert_offer", api.EventOffer{
			Offer: t.offer, Request: r, Hospital: h, DistanceKm: t.distance,
		}))
	}
	e.log.Info("alerte envoyée", "request", requestID, "tier", tier, "rayon_km", radius, "donneurs", len(offers))
	e.notifyStaff(r.HospitalID, "request_status", "Alerte envoyée",
		fmt.Sprintf("%d donneur(s) contacté(s) dans un rayon de %.0f km.", len(offers), radius))
}

func (e *Engine) escalate(r model.BloodRequest) {
	next := r.Tier + 1
	if next >= len(e.cfg.Tiers) {
		e.exhaust(r)
		return
	}
	_, expired, err := e.db.EscalateRequest(r.ID, next, e.cfg.Tiers[next])
	if err != nil {
		e.log.Error("agrandissement du rayon", "err", err)
		return
	}
	for _, o := range expired {
		e.hub.SendUser(o.DonorID, protocol.NewEvent("alert_cancelled", api.EventAlertCancelled{RequestID: r.ID, Reason: "Rayon agrandi"}))
	}
	e.log.Info("rayon agrandi", "request", r.ID, "tier", next, "rayon_km", e.cfg.Tiers[next])
	e.dispatch(r.ID, next)
}

func (e *Engine) exhaust(r model.BloodRequest) {
	r.Status = "exhausted"
	r.UpdatedAt = time.Now().UTC()
	_ = e.db.UpdateRequest(r)
	e.notifyStaff(r.HospitalID, "request_status", "Aucun donneur disponible",
		"Le rayon maximal est atteint sans réponse. Élargissez la recherche manuellement ou contactez la banque de sang régionale.")
	e.hub.SendUsers(e.db.StaffOfHospital(r.HospitalID), protocol.NewEvent("request_status", api.EventRequestStatus{Request: r, Reason: "Aucun donneur trouvé"}))
}

// Respond records a donor answer and notifies the hospital.
func (e *Engine) Respond(offerID, donorID string, accept bool) (model.AlertOffer, model.BloodRequest, error) {
	o, r, cancelled, err := e.db.RespondOffer(offerID, donorID, accept)
	if err != nil {
		return model.AlertOffer{}, model.BloodRequest{}, err
	}
	if accept {
		_ = e.db.SetAvailability(donorID, false)
		h, _ := e.db.Hospital(r.HospitalID)
		donor, _ := e.db.DonorProfile(donorID)
		e.notifyStaff(r.HospitalID, "request_status", "Donneur trouvé",
			fmt.Sprintf("%s (%s%s) a accepté pour %s.", donor.FullName, donor.BloodGroup, donor.Rh, h.Name))
		for _, other := range cancelled {
			e.hub.SendUser(other.DonorID, protocol.NewEvent("alert_cancelled", api.EventAlertCancelled{RequestID: r.ID, Reason: "Un autre donneur a accepté"}))
			e.notify(other.DonorID, "alert", "Alerte annulée", "Un autre donneur a été retenu pour cette demande. Merci !")
		}
	} else {
		e.notifyStaff(r.HospitalID, "request_status", "Refus d'un donneur", "Un donneur a indiqué être indisponible.")
		if len(e.db.PendingOffers(r.ID)) == 0 && r.Tier+1 < len(e.cfg.Tiers) {
			go e.escalate(r)
		}
	}
	e.hub.SendUsers(e.db.StaffOfHospital(r.HospitalID), protocol.NewEvent("request_status", api.EventRequestStatus{Request: r, Reason: "Réponse d'un donneur"}))
	return o, r, nil
}

// Cancel closes a request and informs the donors who were still solicited.
func (e *Engine) Cancel(requestID, status, reason string) (model.BloodRequest, error) {
	pending := e.db.PendingOffers(requestID)
	r, err := e.db.CloseRequest(requestID, status)
	if err != nil {
		return model.BloodRequest{}, err
	}
	for _, o := range pending {
		e.hub.SendUser(o.DonorID, protocol.NewEvent("alert_cancelled", api.EventAlertCancelled{RequestID: r.ID, Reason: reason}))
	}
	e.notifyStaff(r.HospitalID, "request_status", "Demande clôturée", reason)
	e.hub.SendUsers(e.db.StaffOfHospital(r.HospitalID), protocol.NewEvent("request_status", api.EventRequestStatus{Request: r, Reason: reason}))
	return r, nil
}

// remindPendingOffers sends the SMS fallback to donors who did not open the
// app in time.
func (e *Engine) remindPendingOffers() {
	for _, r := range e.db.ListRequests("", "", "searching") {
		for _, o := range e.db.PendingOffers(r.ID) {
			if o.Channel != "push" || o.RemindedAt != nil {
				continue
			}
			if time.Since(o.SentAt) < e.cfg.SMSAfter {
				continue
			}
			u, ok := e.db.UserByID(o.DonorID)
			if !ok {
				continue
			}
			msg := fmt.Sprintf("HEMORA: %s a besoin de sang %s%s. Ouvrez l'application ou répondez OUI.", r.Hospital, r.BloodGroup, r.Rh)
			if err := e.channel.SendSMS(u.Phone, msg); err != nil {
				e.log.Error("SMS de secours", "err", err)
				continue
			}
			_ = e.db.MarkOfferReminded(o.ID)
			e.notify(o.DonorID, "alert", "Rappel SMS", "Un SMS de secours vous a été envoyé pour une demande urgente.")
		}
	}
}

func (e *Engine) remindAppointments() {
	if e.cfg.Appointment <= 0 {
		return
	}
	for _, a := range e.db.DueReminders(e.cfg.Appointment) {
		e.mu.Lock()
		if _, done := e.reminded[a.ID]; done {
			e.mu.Unlock()
			continue
		}
		e.reminded[a.ID] = time.Now()
		e.mu.Unlock()
		h, _ := e.db.Hospital(a.HospitalID)
		msg := fmt.Sprintf("Rappel : rendez-vous de don demain à %s (%s).", a.ScheduledAt.Local().Format("02/01 à 15:04"), h.Name)
		e.notify(a.DonorID, "appointment", "Rendez-vous de don", msg)
		if u, ok := e.db.UserByID(a.DonorID); ok {
			_ = e.channel.SendSMS(u.Phone, "HEMORA: "+msg)
		}
	}
}

func (e *Engine) remindVaccinations() {
	for _, r := range e.db.PendingRemindersBefore(time.Now().UTC()) {
		e.notify(r.UserID, "vaccination", "Rappel de vaccination", r.Message)
		if u, ok := e.db.UserByID(r.UserID); ok {
			_ = e.channel.SendSMS(u.Phone, "HEMORA: "+r.Message)
		}
		_ = e.db.MarkReminderSent(r.ID)
	}
}

func (e *Engine) notify(userID, kind, title, body string) {
	n, err := e.db.AddNotification(model.Notification{UserID: userID, Kind: kind, Title: title, Body: body})
	if err != nil {
		e.log.Error("notification", "err", err)
		return
	}
	e.hub.SendUser(userID, protocol.NewEvent("notification", api.EventNotification{Notification: n}))
	_ = e.channel.SendPush(userID, title, body)
}

func (e *Engine) notifyStaff(hospitalID, kind, title, body string) {
	for _, userID := range e.db.StaffOfHospital(hospitalID) {
		e.notify(userID, kind, title, body)
	}
}

// PublishEpidemic broadcasts a validated alert to the users of the zone.
func (e *Engine) PublishEpidemic(a model.EpidemicAlert) {
	users := e.db.UsersInZone(a.Zone)
	env := protocol.NewEvent("epidemic_alert", api.EventEpidemic{Alert: a})
	for _, userID := range users {
		e.hub.SendUser(userID, env)
		e.notify(userID, "epidemic", a.Title, a.Body)
	}
	e.log.Info("alerte épidémique publiée", "id", a.ID, "zone", a.Zone, "destinataires", len(users))
}

// BroadcastStock pushes a stock change to the hospital staff and its donors.
func (e *Engine) BroadcastStock(item model.StockItem) {
	env := protocol.NewEvent("stock_update", api.EventStock{Item: item})
	e.hub.SendUsers(e.db.StaffOfHospital(item.HospitalID), env)
	for _, s := range e.db.SubscriptionsOfHospital(item.HospitalID) {
		e.hub.SendUser(s.UserID, env)
	}
}

// Announce starts the first radius tier as soon as a request is created.
func (e *Engine) Announce(requestID string) {
	go e.dispatch(requestID, 0)
}
