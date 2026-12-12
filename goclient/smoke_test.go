package client_test

// Test de bout en bout du client Go contre un vrai serveur Hémora.
//
// Il n'est pas lancé par défaut :
//
//	HEMORA_SMOKE=1 go test -run Smoke -v ./...
//
// Le serveur doit écouter sur HEMORA_SMOKE_HOST:8000 (défaut 127.0.0.1) avec
// HEMORA_DEV=true, pour que le code de validation soit renvoyé dans la réponse.

import (
	"context"
	"encoding/json"
	"os"
	"testing"
	"time"

	client "hemora/goclient"
)

func call(t *testing.T, c *client.Client, typ string, data any) map[string]any {
	t.Helper()
	var raw json.RawMessage
	if data != nil {
		encoded, err := json.Marshal(data)
		if err != nil {
			t.Fatalf("%s: encodage: %v", typ, err)
		}
		raw = encoded
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	resp, err := c.Request(ctx, typ, raw)
	if err != nil {
		t.Fatalf("%s: %v", typ, err)
	}
	out := map[string]any{}
	if len(resp) > 0 {
		if err := json.Unmarshal(resp, &out); err != nil {
			t.Fatalf("%s: réponse illisible: %v", typ, err)
		}
	}
	return out
}

func codeOf(err error) string {
	if ce, ok := err.(*client.CallError); ok {
		return ce.Code
	}
	return ""
}

func waitConnected(t *testing.T, c *client.Client) {
	t.Helper()
	deadline := time.After(15 * time.Second)
	for {
		select {
		case change := <-c.States():
			if change.State == client.StateConnected {
				t.Logf("état=%s reconnected=%v", change.State, change.Reconnected)
				return
			}
		case <-deadline:
			t.Fatalf("pas de reconnexion, état=%s", c.State())
		}
	}
}

func TestSmokeAgainstServer(t *testing.T) {
	if os.Getenv("HEMORA_SMOKE") != "1" {
		t.Skip("définir HEMORA_SMOKE=1 et démarrer le serveur")
	}
	host := os.Getenv("HEMORA_SMOKE_HOST")
	if host == "" {
		host = "127.0.0.1"
	}

	c := client.New(client.Options{
		Host:                host,
		Port:                8000,
		TLS:                 true,
		AllowBadCertificate: true,
	})
	defer c.Close()

	start := time.Now()
	if err := c.Connect(context.Background()); err != nil {
		t.Fatalf("connexion: %v", err)
	}
	t.Logf("connecté en %s, état=%s", time.Since(start).Truncate(time.Millisecond), c.State())

	// 1. Sans authentification, un message métier est refusé proprement.
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	_, err := c.Request(ctx, "profile_get", nil)
	cancel()
	if codeOf(err) != "unauthorized" {
		t.Fatalf("avant authentification, attendu unauthorized, reçu %v", err)
	}
	t.Logf("avant authentification: %v", err)

	// 2. Le serveur répond à un ping.
	call(t, c, "ping", nil)
	t.Log("ping: ok")

	// 3. Demande et vérification du code de validation (mode démo).
	phone := os.Getenv("HEMORA_SMOKE_PHONE")
	if phone == "" {
		phone = "+237690000123"
	}
	sent := call(t, c, "auth_request_code", map[string]any{
		"phone":     phone,
		"role":      "client",
		"full_name": "Test Client Go",
	})
	code, _ := sent["dev_code"].(string)
	if code == "" {
		t.Fatalf("dev_code absent : le serveur doit tourner avec HEMORA_DEV=true (%v)", sent)
	}
	t.Logf("code de démonstration reçu: %s", code)

	verified := call(t, c, "auth_verify_code", map[string]any{
		"phone":     phone,
		"code":      code,
		"role":      "client",
		"full_name": "Test Client Go",
	})
	token, _ := verified["token"].(string)
	if token == "" {
		t.Fatalf("jeton absent de la réponse: %v", verified)
	}
	t.Logf("session ouverte, jeton de %d caractères", len(token))

	// 4. Un message authentifié.
	profile := call(t, c, "profile_get", nil)
	if _, ok := profile["user"]; !ok {
		t.Fatalf("profile_get sans user: %v", profile)
	}
	t.Log("profile_get: ok")

	// 5. Un type inconnu rend une erreur, sans couper la session.
	ctx2, cancel2 := context.WithTimeout(context.Background(), 10*time.Second)
	_, err = c.Request(ctx2, "message_inexistant", nil)
	cancel2()
	if err == nil {
		t.Fatal("un type inconnu devrait échouer")
	}
	t.Logf("type inconnu refusé: code=%s", codeOf(err))
	if !c.Connected() {
		t.Fatal("la session a été coupée par un message invalide")
	}

	// 6. Reconnexion : nouvelle connexion, session à rouvrir avec le jeton.
	c.Disconnect()
	if err := c.Connect(context.Background()); err != nil {
		t.Fatalf("reconnexion: %v", err)
	}
	waitConnected(t, c)

	ctx3, cancel3 := context.WithTimeout(context.Background(), 10*time.Second)
	_, err = c.Request(ctx3, "profile_get", nil)
	cancel3()
	if codeOf(err) != "unauthorized" {
		t.Fatalf("après reconnexion, attendu unauthorized, reçu %v", err)
	}
	t.Logf("après reconnexion: %v", err)

	auth := call(t, c, "auth_token", map[string]any{"token": token})
	if _, ok := auth["user"]; !ok {
		t.Fatalf("auth_token: %v", auth)
	}
	t.Log("auth_token: session rouverte")

	// 7. Déconnexion propre.
	call(t, c, "auth_logout", nil)
	t.Log("auth_logout: ok")
	if c.Connected() {
		t.Log("le serveur garde la connexion ouverte après logout")
	}
}
