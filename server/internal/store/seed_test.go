package store

import (
	"path/filepath"
	"testing"

	"hemora/server/internal/model"
)

func TestSeedDemoContientLeJeuDeDemonstration(t *testing.T) {
	db := NewMemory()
	if len(db.Data.Users) == 0 {
		t.Fatal("le mode démo doit créer des comptes")
	}
	if len(db.Data.Donors) == 0 {
		t.Fatal("le mode démo doit créer des donneurs")
	}
	if len(db.Data.Hospitals) != 2 {
		t.Fatalf("hôpitaux = %d, attendu 2", len(db.Data.Hospitals))
	}
	if len(db.Data.Requests) == 0 || len(db.Data.Campaigns) == 0 {
		t.Fatal("le mode démo doit créer demandes et campagnes")
	}
	if _, ok := db.Data.QRCodes["HEM-DEMO-CENTRAL"]; !ok {
		t.Fatal("le mode démo conserve les QR de démonstration")
	}
}

func TestSeedBaseNeContientAucuneDonneeSimulee(t *testing.T) {
	db := NewMemorySeed(SeedBase)
	if len(db.Data.Users) != 0 {
		t.Fatalf("comptes = %d, attendu 0", len(db.Data.Users))
	}
	if len(db.Data.Donors) != 0 || len(db.Data.Requests) != 0 {
		t.Fatal("le mode base ne doit créer ni donneur ni demande")
	}
	if len(db.Data.Campaigns) != 0 || len(db.Data.Epidemics) != 0 {
		t.Fatal("le mode base ne doit créer aucun contenu simulé")
	}
	if len(db.Data.Hospitals) != 2 {
		t.Fatalf("hôpitaux = %d, attendu 2 (annuaire conservé)", len(db.Data.Hospitals))
	}
	for id, h := range db.Data.Hospitals {
		if h.QRToken != "" {
			t.Fatalf("l'hôpital %s garde un QR de démonstration %q", id, h.QRToken)
		}
	}
	if len(db.Data.QRCodes) != 0 {
		t.Fatalf("QR = %d, attendu 0 (générés à la demande)", len(db.Data.QRCodes))
	}
	if got, ok := db.BootstrapHospital(); !ok || got.ID != "hos_central" {
		t.Fatalf("centre de démarrage = %+v, attendu hos_central", got)
	}
}

func TestSeedNoneDonneUneBaseVide(t *testing.T) {
	db := NewMemorySeed(SeedNone)
	if len(db.Data.Users) != 0 || len(db.Data.Hospitals) != 0 || len(db.Data.QRCodes) != 0 {
		t.Fatal("le mode none doit laisser la base vide")
	}
	if _, ok := db.BootstrapHospital(); ok {
		t.Fatal("aucun centre ne doit exister en mode none")
	}
}

func TestParseSeedMode(t *testing.T) {
	cases := map[string]SeedMode{
		"":        SeedDemo,
		"demo":    SeedDemo,
		"DEMO":    SeedDemo,
		"base":    SeedBase,
		"réel":    SeedBase,
		"reel":    SeedBase,
		"none":    SeedNone,
		"vide":    SeedNone,
		"inconnu": SeedDemo,
	}
	for input, want := range cases {
		if got := ParseSeedMode(input); got != want {
			t.Errorf("ParseSeedMode(%q) = %q, attendu %q", input, got, want)
		}
	}
}

func TestOpenNeResemePasUneBaseExistante(t *testing.T) {
	path := filepath.Join(t.TempDir(), "hemora.json")
	first, err := Open(path, SeedBase)
	if err != nil {
		t.Fatalf("ouverture: %v", err)
	}
	if _, err := first.CreateUser(model.User{
		ID: "usr_reel", Phone: "+237655000009", Role: model.RoleClient,
		FullName: "Compte Réel", Status: model.StatusActive,
	}); err != nil {
		t.Fatalf("création: %v", err)
	}

	// Réouvrir en mode none ne doit ni vider le fichier ni le re-semer.
	second, err := Open(path, SeedNone)
	if err != nil {
		t.Fatalf("réouverture: %v", err)
	}
	if _, ok := second.UserByPhone("+237655000009"); !ok {
		t.Fatal("le compte réel a disparu à la réouverture")
	}
	if len(second.Data.Hospitals) != 2 {
		t.Fatalf("hôpitaux = %d, attendu 2", len(second.Data.Hospitals))
	}
}
