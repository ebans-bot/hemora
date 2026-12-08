package server_test

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"net"
	"os"
	"sync"
	"testing"
	"time"

	"hemora/server/internal/auth"
	"hemora/server/internal/engine"
	"hemora/server/internal/hub"
	"hemora/server/internal/notify"
	"hemora/server/internal/protocol"
	"hemora/server/internal/server"
	"hemora/server/internal/store"
)

// ---------- in-process server ----------

type testEnv struct {
	srv  *server.Server
	db   *store.DB
	addr string
}

func startServer(t *testing.T) *testEnv {
	t.Helper()
	return startServerWith(t, store.NewMemory())
}

func startServerWith(t *testing.T, db *store.DB) *testEnv {
	t.Helper()
	h := hub.New()
	channel := notify.NewDevChannel()
	logger := slog.New(slog.NewTextHandler(os.Stderr, &slog.HandlerOptions{Level: slog.LevelWarn}))
	eng := engine.New(db, h, channel, engine.Config{
		Tiers: []float64{5, 10, 20}, TierWait: 300 * time.Millisecond, SMSAfter: 200 * time.Millisecond,
		Appointment: time.Hour, Tick: 50 * time.Millisecond,
	}, logger)
	ctx, cancel := context.WithCancel(context.Background())
	t.Cleanup(cancel)
	eng.Start(ctx)

	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("listen: %v", err)
	}
	srv := server.New(server.Config{Addr: ln.Addr().String(), DevMode: true, IdleTimeout: 10 * time.Second}, db, h, auth.NewOTPStore(), channel, eng, logger)
	go func() { _ = srv.Serve(ctx, ln) }()
	t.Cleanup(srv.Close)
	return &testEnv{srv: srv, db: db, addr: ln.Addr().String()}
}

// ---------- tiny protocol client ----------

type testClient struct {
	t      *testing.T
	conn   net.Conn
	mu     sync.Mutex
	nextID int
	wait   map[string]chan *protocol.Envelope
	events chan *protocol.Envelope
	token  string
	userID string
}

func dial(t *testing.T, addr string) *testClient {
	t.Helper()
	conn, err := net.DialTimeout("tcp", addr, 3*time.Second)
	if err != nil {
		t.Fatalf("dial: %v", err)
	}
	c := &testClient{t: t, conn: conn, wait: map[string]chan *protocol.Envelope{}, events: make(chan *protocol.Envelope, 128)}
	go c.readLoop()
	t.Cleanup(func() { _ = conn.Close() })
	return c
}

func (c *testClient) readLoop() {
	for {
		env, err := protocol.ReadFrame(c.conn)
		if err != nil {
			return
		}
		if env.Event != "" {
			select {
			case c.events <- env:
			default:
			}
			continue
		}
		c.mu.Lock()
		ch, ok := c.wait[env.ID]
		delete(c.wait, env.ID)
		c.mu.Unlock()
		if ok {
			ch <- env
		}
	}
}

func (c *testClient) call(msgType string, payload any) *protocol.Envelope {
	c.t.Helper()
	c.mu.Lock()
	c.nextID++
	id := fmt.Sprintf("t%d", c.nextID)
	ch := make(chan *protocol.Envelope, 1)
	c.wait[id] = ch
	c.mu.Unlock()

	env, err := protocol.NewRequest(id, msgType, payload)
	if err != nil {
		c.t.Fatalf("build %s: %v", msgType, err)
	}
	if err := protocol.WriteFrame(c.conn, env); err != nil {
		c.t.Fatalf("write %s: %v", msgType, err)
	}
	select {
	case resp := <-ch:
		return resp
	case <-time.After(5 * time.Second):
		c.t.Fatalf("timeout waiting for %s", msgType)
		return nil
	}
}

func (c *testClient) mustCall(msgType string, payload any, out any) {
	c.t.Helper()
	resp := c.call(msgType, payload)
	if resp.OK == nil || !*resp.OK {
		code := "?"
		msg := ""
		if resp.Error != nil {
			code, msg = resp.Error.Code, resp.Error.Message
		}
		c.t.Fatalf("%s failed: %s %s", msgType, code, msg)
	}
	if out != nil && len(resp.Data) > 0 {
		if err := json.Unmarshal(resp.Data, out); err != nil {
			c.t.Fatalf("%s decode: %v", msgType, err)
		}
	}
}

func (c *testClient) waitEvent(name string, match func(*protocol.Envelope) bool, timeout time.Duration) *protocol.Envelope {
	c.t.Helper()
	deadline := time.After(timeout)
	for {
		select {
		case env := <-c.events:
			if env.Event == name && (match == nil || match(env)) {
				return env
			}
		case <-deadline:
			c.t.Fatalf("timeout waiting for event %s", name)
			return nil
		}
	}
}

// login runs the two-step SMS flow and returns the closed-over session.
func login(t *testing.T, addr, phone string) *testClient {
	t.Helper()
	c := dial(t, addr)
	var codeRes struct {
		DevCode string `json:"dev_code"`
	}
	c.mustCall("auth_request_code", map[string]string{"phone": phone}, &codeRes)
	if codeRes.DevCode == "" {
		t.Fatal("dev code missing")
	}
	var authRes struct {
		Token string `json:"token"`
		User  struct{ ID, Role string }
	}
	c.mustCall("auth_verify_code", map[string]any{"phone": phone, "code": codeRes.DevCode}, &authRes)
	c.token, c.userID = authRes.Token, authRes.User.ID
	return c
}

// ---------- tests ----------

func TestAuthRejectsWrongCode(t *testing.T) {
	env := startServer(t)
	c := dial(t, env.addr)
	var codeRes struct {
		DevCode string `json:"dev_code"`
	}
	c.mustCall("auth_request_code", map[string]string{"phone": "+237690000001"}, &codeRes)
	resp := c.call("auth_verify_code", map[string]any{"phone": "+237690000001", "code": "000000"})
	if resp.OK == nil || *resp.OK {
		t.Fatal("wrong code should fail")
	}
}

func TestCoreBloodRequestFlow(t *testing.T) {
	env := startServer(t)
	donor := login(t, env.addr, "+237690000001")
	staff := login(t, env.addr, "+237690000002")
	client := login(t, env.addr, "+237690000003")

	// The donor sees its locked analyses.
	var locked struct {
		Locked  bool  `json:"locked"`
		Results []any `json:"results"`
	}
	donor.mustCall("results_get", map[string]any{}, &locked)
	if !locked.Locked || len(locked.Results) != 0 {
		t.Fatalf("expected locked results, got %+v", locked)
	}
	var unlocked struct {
		Unlocked bool   `json:"unlocked"`
		Warning  string `json:"warning"`
		Results  []struct{ HIV string }
	}
	donor.mustCall("results_get", map[string]any{"password": "1234"}, &unlocked)
	if !unlocked.Unlocked || len(unlocked.Results) != 3 || unlocked.Warning == "" {
		t.Fatalf("expected 3 unlocked results, got %+v", unlocked)
	}
	resp := donor.call("results_get", map[string]any{"password": "bad"})
	if resp.OK == nil || *resp.OK {
		t.Fatal("bad password should fail")
	}

	// Stock update is broadcast to subscribers (the demo donor follows the centre).
	staff.mustCall("stock_update", map[string]any{"blood_group": "O", "rh": "-", "units": 3}, nil)
	donor.waitEvent("stock_update", nil, 3*time.Second)

	// Hospital creates an urgent O- request.
	var created struct {
		Request struct {
			ID string `json:"id"`
		}
	}
	staff.mustCall("request_create", map[string]any{
		"blood_group": "O", "rh": "-", "units": 1, "urgency": "critical", "note": "test",
	}, &created)
	reqID := created.Request.ID
	if reqID == "" {
		t.Fatal("request id missing")
	}

	// The nearby O- donor is alerted.
	var offerID string
	donor.waitEvent("alert_offer", func(e *protocol.Envelope) bool {
		var ev struct {
			Offer   struct{ ID, RequestID string }
			Request struct{ ID string }
		}
		if err := json.Unmarshal(e.Data, &ev); err != nil {
			return false
		}
		if ev.Offer.RequestID == reqID || ev.Request.ID == reqID {
			offerID = ev.Offer.ID
			return true
		}
		return false
	}, 5*time.Second)
	if offerID == "" {
		t.Fatal("offer id missing")
	}

	// The donor accepts; the hospital is notified and the request is covered.
	var answer struct {
		Message string `json:"message"`
	}
	donor.mustCall("alert_response", map[string]any{"offer_id": offerID, "accept": true}, &answer)
	staff.waitEvent("request_status", func(e *protocol.Envelope) bool {
		var ev struct {
			Request struct {
				ID     string `json:"id"`
				Status string `json:"status"`
			}
		}
		_ = json.Unmarshal(e.Data, &ev)
		return ev.Request.ID == reqID && ev.Request.Status == "donor_found"
	}, 5*time.Second)

	// Le client prend l'initiative (D2) : proposition de don acceptée par
	// l'hôpital, qui fixe le rendez-vous. Rien n'est planifié sans sa décision.
	var proposal struct {
		Proposal struct {
			ID string `json:"id"`
		}
	}
	client.mustCall("proposal_create", map[string]any{
		"hospital_id": "hos_central", "kind": "donation",
		"blood_group": "O", "rh": "-", "slot_hint": "matin",
		"message": "Disponible samedi matin",
	}, &proposal)
	if proposal.Proposal.ID == "" {
		t.Fatal("proposal id missing")
	}

	var queue struct {
		Proposals []struct {
			ID string `json:"id"`
		}
	}
	staff.mustCall("proposal_list", map[string]any{"status": "pending"}, &queue)
	if len(queue.Proposals) == 0 {
		t.Fatal("la file de l'hôpital doit contenir la proposition")
	}

	var decided struct {
		Proposal struct {
			Status        string `json:"status"`
			AppointmentID string `json:"appointment_id"`
		}
	}
	staff.mustCall("proposal_decide", map[string]any{"id": proposal.Proposal.ID, "accept": true}, &decided)
	if decided.Proposal.Status != "accepted" || decided.Proposal.AppointmentID == "" {
		t.Fatalf("proposition acceptée sans rendez-vous: %+v", decided.Proposal)
	}

	var mine struct {
		Proposals []struct{ ID, Status string }
	}
	client.mustCall("proposal_list", map[string]any{}, &mine)
	found := false
	for _, p := range mine.Proposals {
		if p.ID == proposal.Proposal.ID && p.Status == "accepted" {
			found = true
		}
	}
	if !found {
		t.Fatal("le client doit voir sa proposition acceptée")
	}

	// Le parcours se termine par l'enregistrement du don (D3) : c'est l'hôpital
	// qui clôt la demande, il n'y a plus de livraison.
	staff.mustCall("donation_record", map[string]any{"donor_id": "usr_donor"}, nil)

	// The request is now fulfilled.
	var got struct {
		Request struct{ Status string }
	}
	staff.mustCall("request_get", map[string]any{"id": reqID}, &got)
	if got.Request.Status != "fulfilled" {
		t.Fatalf("request status = %q, want fulfilled", got.Request.Status)
	}
}

func TestQuizAndTraining(t *testing.T) {
	env := startServer(t)
	donor := login(t, env.addr, "+237690000001")

	var quiz struct {
		Questions []struct {
			ID      string `json:"id"`
			Options []struct{ ID string }
		}
	}
	donor.mustCall("quiz_get", map[string]any{"theme_id": "qzt_blood"}, &quiz)
	if len(quiz.Questions) != 5 {
		t.Fatalf("expected 5 questions, got %d", len(quiz.Questions))
	}
	answers := make([]map[string]string, 0, len(quiz.Questions))
	for _, q := range quiz.Questions {
		answers = append(answers, map[string]string{"question_id": q.ID, "option_id": q.Options[0].ID})
	}
	var attempt struct {
		Attempt struct {
			Total int `json:"total"`
			Score int `json:"score"`
			Lines []struct {
				Correct       bool   `json:"correct"`
				CorrectOption string `json:"correct_option"`
			}
		}
	}
	donor.mustCall("quiz_submit", map[string]any{"theme_id": "qzt_blood", "answers": answers}, &attempt)
	if attempt.Attempt.Total != 5 {
		t.Fatalf("total = %d", attempt.Attempt.Total)
	}

	var att struct {
		Attestation struct{ Reference string }
	}
	donor.mustCall("training_complete", map[string]any{"id": "trn_cholera"}, &att)
	if att.Attestation.Reference == "" {
		t.Fatal("attestation reference missing")
	}
}

// D2 : la demande de sang est un acte hospitalier. Un client ne peut pas en
// créer une, même pour un proche.
func TestClientCannotCreateBloodRequest(t *testing.T) {
	env := startServer(t)
	client := login(t, env.addr, "+237690000004")

	resp := client.call("request_create", map[string]any{
		"hospital_id": "hos_central", "blood_group": "A", "rh": "+", "units": 2, "urgency": "urgent",
	})
	if resp.OK != nil && *resp.OK {
		t.Fatal("un client ne doit pas pouvoir créer une demande de sang")
	}
}

func TestHospitalValidatesSecondHospitalAccount(t *testing.T) {
	env := startServer(t)
	staff := login(t, env.addr, "+237690000002")

	// A brand new hospital account stays pending.
	courier := dial(t, env.addr)
	var codeRes struct {
		DevCode string `json:"dev_code"`
	}
	courier.mustCall("auth_request_code", map[string]string{"phone": "+237699999999", "role": "hospital", "full_name": "Dr Nouveau"}, &codeRes)
	resp := courier.call("auth_verify_code", map[string]any{"phone": "+237699999999", "code": codeRes.DevCode, "role": "hospital", "full_name": "Dr Nouveau"})
	if resp.OK != nil && *resp.OK {
		t.Fatal("pending account must not log in")
	}
	if resp.Error == nil || resp.Error.Code != "pending_validation" {
		t.Fatalf("expected pending_validation, got %+v", resp.Error)
	}

	staff.mustCall("account_validate", map[string]any{"phone": "+237699999999", "active": true}, nil)

	var codeRes2 struct {
		DevCode string `json:"dev_code"`
	}
	courier2 := dial(t, env.addr)
	courier2.mustCall("auth_request_code", map[string]string{"phone": "+237699999999"}, &codeRes2)
	var authRes struct{ Token string }
	courier2.mustCall("auth_verify_code", map[string]any{"phone": "+237699999999", "code": codeRes2.DevCode}, &authRes)
	if authRes.Token == "" {
		t.Fatal("validated hospital should log in")
	}
}

// En mode données réelles (SeedBase), aucun compte n'est simulé. Le premier
// compte hôpital doit donc être activé et rattaché au centre de référence :
// sans cela, personne ne pourrait valider les comptes suivants.
func TestFirstHospitalAccountBootstrapsRealDatabase(t *testing.T) {
	env := startServerWith(t, store.NewMemorySeed(store.SeedBase))
	if stats := env.db.Stats(); stats["users"] != 0 {
		t.Fatalf("SeedBase must not create accounts, got %d", stats["users"])
	}

	staff := dial(t, env.addr)
	var codeRes struct {
		DevCode string `json:"dev_code"`
	}
	staff.mustCall("auth_request_code", map[string]string{
		"phone": "+237655000001", "role": "hospital", "full_name": "Dr Réel",
	}, &codeRes)

	var authRes struct {
		Token    string
		User     struct{ Status, Role string }
		Hospital *struct{ ID, Name string }
	}
	staff.mustCall("auth_verify_code", map[string]any{
		"phone": "+237655000001", "code": codeRes.DevCode,
		"role": "hospital", "full_name": "Dr Réel",
	}, &authRes)
	if authRes.User.Status != "active" {
		t.Fatalf("premier compte hôpital attendu actif, obtenu %q", authRes.User.Status)
	}
	if authRes.Hospital == nil || authRes.Hospital.ID != "hos_central" {
		t.Fatalf("compte non rattaché au centre de référence: %+v", authRes.Hospital)
	}

	// Un coursier créé ensuite reste en attente, puis validé par cet hôpital.
	courier := dial(t, env.addr)
	var courierCode struct {
		DevCode string `json:"dev_code"`
	}
	courier.mustCall("auth_request_code", map[string]string{
		"phone": "+237655000002", "role": "hospital", "full_name": "Dr Réel Ouest",
	}, &courierCode)
	resp := courier.call("auth_verify_code", map[string]any{
		"phone": "+237655000002", "code": courierCode.DevCode,
		"role": "hospital", "full_name": "Dr Réel Ouest",
	})
	if resp.Error == nil || resp.Error.Code != "pending_validation" {
		t.Fatalf("coursier attendu en attente, obtenu %+v", resp.Error)
	}
	staff.mustCall("account_validate", map[string]any{"phone": "+237655000002", "active": true}, nil)
	if u, ok := env.db.UserByPhone("+237655000002"); !ok || u.Status != "active" {
		t.Fatalf("coursier non activé: %+v", u)
	}
}

// Une inscription réelle doit conserver le groupe sanguin et la ville saisis :
// c'est ce qui détermine les alertes reçues par le donneur.
func TestDonorRegistrationKeepsBloodGroupAndCity(t *testing.T) {
	env := startServerWith(t, store.NewMemorySeed(store.SeedBase))
	donor := dial(t, env.addr)
	var codeRes struct {
		DevCode string `json:"dev_code"`
	}
	donor.mustCall("auth_request_code", map[string]string{
		"phone": "+237655000010", "role": "client", "full_name": "Donneuse Réelle",
	}, &codeRes)

	var authRes struct {
		Token string
		Donor struct {
			BloodGroup string  `json:"blood_group"`
			Rh         string  `json:"rh"`
			City       string  `json:"city"`
			Lat        float64 `json:"lat"`
			Lng        float64 `json:"lng"`
			Available  bool    `json:"available"`
		}
	}
	donor.mustCall("auth_verify_code", map[string]any{
		"phone": "+237655000010", "code": codeRes.DevCode, "role": "client",
		"full_name": "Donneuse Réelle", "blood_group": "AB", "rh": "-",
		"city": "Douala", "lat": 4.0511, "lng": 9.7679,
	}, &authRes)
	if authRes.Token == "" {
		t.Fatal("inscription donneur refusée")
	}
	if authRes.Donor.BloodGroup != "AB" || authRes.Donor.Rh != "-" {
		t.Fatalf("groupe = %s%s, attendu AB-", authRes.Donor.BloodGroup, authRes.Donor.Rh)
	}
	if authRes.Donor.City != "Douala" || authRes.Donor.Lat == 0 {
		t.Fatalf("ville/position = %s (%v,%v)", authRes.Donor.City, authRes.Donor.Lat, authRes.Donor.Lng)
	}
	if !authRes.Donor.Available {
		t.Fatal("un nouveau donneur doit être disponible")
	}
}

func TestUnknownMessageType(t *testing.T) {
	env := startServer(t)
	donor := login(t, env.addr, "+237690000001")
	resp := donor.call("does_not_exist", map[string]any{})
	if resp.OK == nil || *resp.OK {
		t.Fatal("unknown type must fail")
	}
	if resp.Error == nil || resp.Error.Code != protocol.CodeUnsupported {
		t.Fatalf("error = %+v", resp.Error)
	}
}

func TestHospitalPublishesContent(t *testing.T) {
	env := startServer(t)
	staff := login(t, env.addr, "+237690000002")
	client := login(t, env.addr, "+237690000001")

	// Le personnel publie un quiz ; la clé de correction reste au serveur.
	var created struct {
		Theme struct {
			ID    string `json:"id"`
			Title string `json:"title"`
		} `json:"theme"`
	}
	staff.mustCall("quiz_theme_create", map[string]any{
		"title":       "Sécurité transfusionnelle",
		"description": "Publié par le centre",
		"questions": []map[string]any{
			{
				"prompt":        "Quel groupe est donneur universel ?",
				"explanation":   "O− est le donneur universel.",
				"options":       []string{"O−", "AB+", "A+"},
				"correct_index": 0,
			},
		},
	}, &created)
	if created.Theme.ID == "" {
		t.Fatal("quiz non créé")
	}

	var quiz struct {
		Questions []struct {
			ID      string `json:"id"`
			Options []struct{ ID string }
		} `json:"questions"`
	}
	client.mustCall("quiz_get", map[string]any{"theme_id": created.Theme.ID}, &quiz)
	if len(quiz.Questions) != 1 || len(quiz.Questions[0].Options) != 3 {
		t.Fatalf("quiz mal publié: %+v", quiz)
	}

	var attempt struct {
		Attempt struct {
			Score  int  `json:"score"`
			Total  int  `json:"total"`
			Passed bool `json:"passed"`
		} `json:"attempt"`
	}
	client.mustCall("quiz_submit", map[string]any{
		"theme_id": created.Theme.ID,
		"answers": []map[string]any{
			{"question_id": quiz.Questions[0].ID, "option_id": quiz.Questions[0].Options[0].ID},
		},
	}, &attempt)
	if attempt.Attempt.Score != 1 || !attempt.Attempt.Passed {
		t.Fatalf("la bonne réponse doit être comptée: %+v", attempt.Attempt)
	}

	// Publier du contenu reste un acte hospitalier.
	resp := client.call("quiz_theme_create", map[string]any{
		"title":     "Interdit",
		"questions": []map[string]any{},
	})
	if resp.OK == nil || *resp.OK {
		t.Fatal("un client ne doit pas publier de quiz")
	}

	// Une formation se publie avec ses leçons, dans l'ordre reçu.
	var training struct {
		Training struct {
			ID string `json:"id"`
		} `json:"training"`
	}
	staff.mustCall("training_create", map[string]any{
		"title":       "Préparer son don",
		"theme":       "Don de sang",
		"description": "Deux leçons",
		"lessons": []map[string]any{
			{"title": "Avant le don", "body": "Buvez de l'eau."},
			{"title": "Après le don", "body": "Reposez-vous."},
		},
	}, &training)
	if training.Training.ID == "" {
		t.Fatal("formation non créée")
	}

	var list struct {
		Trainings []struct {
			ID string `json:"id"`
		} `json:"trainings"`
	}
	client.mustCall("training_list", map[string]any{}, &list)
	found := false
	for _, item := range list.Trainings {
		if item.ID == training.Training.ID {
			found = true
		}
	}
	if !found {
		t.Fatal("la formation publiée doit apparaître côté client")
	}

	var detail struct {
		Training struct {
			Lessons []struct {
				Title    string `json:"title"`
				Position int    `json:"position"`
			} `json:"lessons"`
		} `json:"training"`
	}
	client.mustCall("training_get", map[string]any{"id": training.Training.ID}, &detail)
	if len(detail.Training.Lessons) != 2 || detail.Training.Lessons[0].Position != 1 {
		t.Fatalf("leçons mal enregistrées: %+v", detail.Training.Lessons)
	}
}
