package store

import (
	"strings"
	"time"

	"hemora/server/internal/auth"
	"hemora/server/internal/model"
)

// SeedMode choisit le contenu initial écrit quand le fichier de données est
// absent. Il permet de passer du jeu de démonstration de l'école à un serveur
// alimenté uniquement par de vraies inscriptions.
type SeedMode string

const (
	// SeedDemo : jeu de démonstration complet (deux hôpitaux, donneurs,
	// demandes, campagnes, quiz, alertes épidémiques, etc.).
	SeedDemo SeedMode = "demo"
	// SeedBase : infrastructure seule — l'annuaire des hôpitaux et leurs QR.
	// Aucun compte, aucun donneur, aucune demande : tout vient des vraies
	// inscriptions faites depuis l'application.
	SeedBase SeedMode = "base"
	// SeedNone : base totalement vide, même l'annuaire des hôpitaux.
	SeedNone SeedMode = "none"
)

// ParseSeedMode lit HEMORA_SEED. Une valeur inconnue retombe sur le mode démo
// pour ne jamais démarrer par surprise sur une base vide.
func ParseSeedMode(v string) SeedMode {
	switch strings.ToLower(strings.TrimSpace(v)) {
	case "demo", "":
		return SeedDemo
	case "base", "reel", "réel", "real":
		return SeedBase
	case "none", "vide", "empty":
		return SeedNone
	}
	return SeedDemo
}

// Description rend le mode lisible dans les journaux de démarrage.
func (m SeedMode) Description() string {
	switch m {
	case SeedBase:
		return "base (annuaire des hôpitaux seulement, aucune donnée simulée)"
	case SeedNone:
		return "none (base vide)"
	default:
		return "demo (jeu de démonstration complet)"
	}
}

// seed builds the initial dataset according to the chosen mode. Every write
// goes straight into the in-memory Data (no locking needed, the caller owns a
// fresh DB).
func seed(d *Data, mode SeedMode) {
	switch mode {
	case SeedNone:
		return
	case SeedBase:
		seedHospitals(d, false)
	default:
		seedDemo(d)
	}
}

// seedHospitals registers the hospital directory. demo=true also installs the
// fixed demonstration QR tokens; otherwise the tokens are generated on first
// use by the hospital staff screen.
func seedHospitals(d *Data, demo bool) {
	d.Hospitals["hos_central"] = model.Hospital{
		ID: "hos_central", Name: "Hôpital Central de Yaoundé", City: "Yaoundé",
		Address: "Rue Henri Dunant, Centre-ville", Phone: "+237222230000",
		Lat: 3.8667, Lng: 11.5167,
		Description: "Hôpital de référence de la région du Centre. Service de transfusion sanguine ouvert 24h/24.",
		Specialties: []string{"Hématologie", "Chirurgie", "Maternité", "Pédiatrie", "Urgences"},
		Programs:    []string{"Banque de sang", "Programme mère-enfant", "Dépistage drépanocytose"},
		OpenHours:   "24h/24, 7j/7", Validated: true,
	}
	d.Hospitals["hos_bafoussam"] = model.Hospital{
		ID: "hos_bafoussam", Name: "Hôpital Régional de Bafoussam", City: "Bafoussam",
		Address: "Avenue de la Réunification", Phone: "+237233440000",
		Lat: 5.4781, Lng: 10.4176,
		Description: "Hôpital régional de l'Ouest. Réserve de sang sous tension pendant la saison des pluies.",
		Specialties: []string{"Médecine générale", "Chirurgie", "Maternité", "Urgences"},
		Programs:    []string{"Banque de sang", "Campagnes de vaccination"},
		OpenHours:   "24h/24, 7j/7", Validated: true,
	}
	if !demo {
		return
	}
	h := d.Hospitals["hos_central"]
	h.QRToken = "HEM-DEMO-CENTRAL"
	d.Hospitals["hos_central"] = h
	h = d.Hospitals["hos_bafoussam"]
	h.QRToken = "HEM-DEMO-BAFOUSSAM"
	d.Hospitals["hos_bafoussam"] = h
	d.QRCodes["HEM-DEMO-CENTRAL"] = "hos_central"
	d.QRCodes["HEM-DEMO-BAFOUSSAM"] = "hos_bafoussam"
	d.QRSequence = 2
}

// seedDemo builds a coherent demo dataset: two hospitals, a dozen donors around
// Yaoundé and Bafoussam, one hospital account, one courier and a family with a
// child.
func seedDemo(d *Data) {
	now := time.Now().UTC()

	seedHospitals(d, true)

	// ---------- accounts ----------
	addUser(d, model.User{ID: "usr_donor", Phone: "+237690000001", Role: model.RoleClient, FullName: "Aïcha Ngo Bassong", Status: model.StatusActive, CreatedAt: now.AddDate(0, -8, 0)})
	addUser(d, model.User{ID: "usr_staff", Phone: "+237690000002", Role: model.RoleHospital, FullName: "Dr Marthe Ewane", Status: model.StatusActive, CreatedAt: now.AddDate(0, -10, 0)})
	addUser(d, model.User{ID: "usr_client_bafoussam", Phone: "+237690000003", Role: model.RoleClient, FullName: "Serge Mbarga", Status: model.StatusActive, CreatedAt: now.AddDate(0, -6, 0)})
	addUser(d, model.User{ID: "usr_patient", Phone: "+237690000004", Role: model.RoleClient, FullName: "Famille Atangana", Status: model.StatusActive, CreatedAt: now.AddDate(0, -2, 0)})
	addUser(d, model.User{ID: "usr_staff_ouest", Phone: "+237690000005", Role: model.RoleHospital, FullName: "Dr Paul Tchoumi", Status: model.StatusActive, CreatedAt: now.AddDate(0, -9, 0)})
	addUser(d, model.User{ID: "usr_guardian", Phone: "+237690000006", Role: model.RoleClient, FullName: "Clarisse Mballa", Status: model.StatusActive, CreatedAt: now.AddDate(0, -4, 0)})

	d.Staff["usr_staff"] = model.HospitalStaff{UserID: "usr_staff", HospitalID: "hos_central", Position: "Responsable de la banque de sang"}
	d.Staff["usr_staff_ouest"] = model.HospitalStaff{UserID: "usr_staff_ouest", HospitalID: "hos_bafoussam", Position: "Médecin transfuseur"}

	// ---------- donors ----------
	demoHash, _ := auth.HashPassword("1234")
	donors := []struct {
		id, name, phone, group, rh string
		lat, lng                   float64
		city                       string
		available                  bool
		lastDonationDays           int // 0 = never
		donations                  int
	}{
		{"usr_donor", "Aïcha Ngo Bassong", "+237690000001", "O", "-", 3.8700, 11.5100, "Yaoundé", true, 100, 4},
		{"usr_d2", "Yannick Fotso", "+237690000102", "A", "+", 3.8480, 11.5020, "Yaoundé", true, 40, 6},
		{"usr_d3", "Sandrine Mballa", "+237690000103", "B", "+", 3.8900, 11.5300, "Yaoundé", true, 200, 2},
		{"usr_d4", "Ibrahim Sali", "+237690000104", "O", "+", 3.8600, 11.4900, "Yaoundé", true, 120, 5},
		{"usr_d5", "Nadège Tchoumi", "+237690000105", "AB", "+", 3.8800, 11.5050, "Yaoundé", true, 60, 3},
		{"usr_d6", "Emmanuel Nkolo", "+237690000106", "O", "-", 3.8300, 11.5400, "Yaoundé", true, 95, 8},
		{"usr_d7", "Grâce Abena", "+237690000107", "A", "-", 3.9000, 11.5500, "Yaoundé", false, 20, 1},
		{"usr_d8", "Paul Etoundi", "+237690000108", "B", "-", 3.8150, 11.4800, "Yaoundé", true, 80, 4},
		{"usr_d9", "Mireille Ndongo", "+237690000109", "O", "+", 4.0500, 11.5000, "Yaoundé", false, 150, 3},
		{"usr_d10", "Cédric Mbarga", "+237690000110", "A", "+", 3.7500, 11.6000, "Yaoundé", true, 45, 7},
		{"usr_d11", "Fatou Bello", "+237690000111", "O", "+", 4.2000, 11.3000, "Yaoundé", true, 210, 2},
		{"usr_d12", "Joseph Kamdem", "+237690000112", "B", "+", 3.9500, 11.4500, "Yaoundé", true, 30, 9},
		{"usr_d13", "Hermine Kengne", "+237690000113", "O", "-", 5.4800, 10.4100, "Bafoussam", true, 130, 5},
		{"usr_d14", "Alain Nana", "+237690000114", "A", "+", 5.5000, 10.4000, "Bafoussam", true, 70, 3},
	}
	for i, dn := range donors {
		d.Users[dn.id] = model.User{ID: dn.id, Phone: dn.phone, Role: model.RoleClient, FullName: dn.name, Status: model.StatusActive, CreatedAt: now.AddDate(0, -6, -i)}
		d.UsersByPhone[dn.phone] = dn.id
		p := model.DonorProfile{
			UserID: dn.id, BloodGroup: dn.group, Rh: dn.rh, City: dn.city,
			Lat: dn.lat, Lng: dn.lng, Available: dn.available,
			TotalDonations: dn.donations,
		}
		if dn.lastDonationDays > 0 {
			last := now.AddDate(0, 0, -dn.lastDonationDays)
			eligible := last.Add(90 * 24 * time.Hour)
			p.LastDonationAt = &last
			p.EligibleAt = &eligible
		}
		d.Donors[dn.id] = p
	}

	// The demo donor has locked results: password "1234".
	p := d.Donors["usr_donor"]
	p.AnalysesLocked = true
	p.AnalysesHash = demoHash
	d.Donors["usr_donor"] = p

	// Subscriptions.
	for _, id := range []string{"usr_donor", "usr_d2", "usr_d3", "usr_d4", "usr_d6", "usr_d12"} {
		s := model.Subscription{ID: "sub_" + id, UserID: id, HospitalID: "hos_central", CreatedAt: now.AddDate(0, -3, 0)}
		d.Subs[s.ID] = s
	}
	d.Subs["sub_guardian"] = model.Subscription{ID: "sub_guardian", UserID: "usr_guardian", HospitalID: "hos_central", CreatedAt: now.AddDate(0, -2, 0)}
	d.Subs["sub_d13"] = model.Subscription{ID: "sub_d13", UserID: "usr_d13", HospitalID: "hos_bafoussam", CreatedAt: now.AddDate(0, -1, 0)}

	// ---------- stock ----------
	type row struct {
		hospital, group, rh string
		units               int
	}
	for _, s := range []row{
		{"hos_central", "O", "-", 2}, {"hos_central", "O", "+", 8},
		{"hos_central", "A", "-", 1}, {"hos_central", "A", "+", 5},
		{"hos_central", "B", "-", 2}, {"hos_central", "B", "+", 4},
		{"hos_central", "AB", "-", 0}, {"hos_central", "AB", "+", 3},
		{"hos_bafoussam", "O", "-", 0}, {"hos_bafoussam", "O", "+", 3},
		{"hos_bafoussam", "A", "+", 2}, {"hos_bafoussam", "B", "+", 6},
		{"hos_bafoussam", "AB", "+", 1}, {"hos_bafoussam", "A", "-", 1},
	} {
		d.Stock[StockKey(s.hospital, s.group, s.rh)] = model.StockItem{
			HospitalID: s.hospital, BloodGroup: s.group, Rh: s.rh,
			Units: s.units, UpdatedAt: now.Add(-2 * time.Hour), LowLevel: s.units <= 3,
		}
	}

	// ---------- history: donations, results, appointments ----------
	for i, days := range []int{100, 195, 280} {
		donationID := "don_demo_" + string(rune('a'+i))
		d.Donations[donationID] = model.Donation{
			ID: donationID, DonorID: "usr_donor", HospitalID: "hos_central",
			DonatedAt: now.AddDate(0, 0, -days), BloodGroup: "O", Rh: "-", Status: "validated",
		}
		d.Results["res_demo_"+string(rune('a'+i))] = model.TestResult{
			ID: "res_demo_" + string(rune('a'+i)), DonationID: donationID, DonorID: "usr_donor", HospitalID: "hos_central",
			HIV: "négatif", HepatitisB: "négatif", HepatitisC: "négatif", Syphilis: "négatif", Malaria: "négatif",
			Hemoglobin: 13.4 + float64(i)*0.2, CreatedAt: now.AddDate(0, 0, -days+1),
		}
	}
	d.Appointments["apt_demo_done"] = model.Appointment{
		ID: "apt_demo_done", DonorID: "usr_donor", DonorName: "Aïcha Ngo Bassong", HospitalID: "hos_central", Hospital: "Hôpital Central de Yaoundé",
		ScheduledAt: now.AddDate(0, 0, -100), Status: "done", CreatedAt: now.AddDate(0, 0, -110),
	}
	d.Appointments["apt_demo_next"] = model.Appointment{
		ID: "apt_demo_next", DonorID: "usr_donor", DonorName: "Aïcha Ngo Bassong", HospitalID: "hos_central", Hospital: "Hôpital Central de Yaoundé",
		ScheduledAt: now.AddDate(0, 0, 3), Status: "booked", CreatedAt: now.AddDate(0, 0, -1),
	}
	d.Appointments["apt_d2"] = model.Appointment{
		ID: "apt_d2", DonorID: "usr_d2", DonorName: "Yannick Fotso", HospitalID: "hos_central", Hospital: "Hôpital Central de Yaoundé",
		ScheduledAt: now.AddDate(0, 0, 1).Add(3 * time.Hour), Status: "booked", CreatedAt: now.Add(-4 * time.Hour),
	}

	// ---------- demo requests ----------
	d.Requests["req_demo_urgent"] = model.BloodRequest{
		ID: "req_demo_urgent", HospitalID: "hos_central", Hospital: "Hôpital Central de Yaoundé",
		CreatedBy: "usr_staff", BloodGroup: "O", Rh: "-", Units: 2, Urgency: "critical",
		Status: "searching", Note: "Hémorragie post-partum, bloc opératoire 2", RadiusKm: 0, Tier: 0,
		PatientName: "Patiente maternité", CreatedAt: now.Add(-3 * time.Minute), UpdatedAt: now.Add(-3 * time.Minute),
	}
	d.Requests["req_demo_done"] = model.BloodRequest{
		ID: "req_demo_done", HospitalID: "hos_bafoussam", Hospital: "Hôpital Régional de Bafoussam",
		CreatedBy: "usr_staff_ouest", BloodGroup: "O", Rh: "+", Units: 1, Urgency: "urgent",
		Status: "fulfilled", RadiusKm: 10, Tier: 1, Accepted: 1, PatientName: "Patient chirurgie",
		CreatedAt: now.AddDate(0, 0, -5), UpdatedAt: now.AddDate(0, 0, -4),
	}

	// ---------- sante mere-enfant ----------
	d.Children["chl_demo"] = model.Child{
		ID: "chl_demo", GuardianID: "usr_guardian", FullName: "Kevin Mballa", BirthDate: now.AddDate(0, -14, 0), Sex: "M", CreatedAt: now.AddDate(0, -13, 0),
	}
	d.Vaccinations["vac_1"] = model.Vaccination{ID: "vac_1", ChildID: "chl_demo", ChildName: "Kevin Mballa", HospitalID: "hos_central", Hospital: "Hôpital Central de Yaoundé", Vaccine: "BCG", DoseNumber: 1, AdministeredAt: now.AddDate(0, -14, 0)}
	d.Vaccinations["vac_2"] = model.Vaccination{ID: "vac_2", ChildID: "chl_demo", ChildName: "Kevin Mballa", HospitalID: "hos_central", Hospital: "Hôpital Central de Yaoundé", Vaccine: "Penta", DoseNumber: 1, AdministeredAt: now.AddDate(0, -12, 0)}
	next := now.AddDate(0, 0, 12)
	d.Vaccinations["vac_3"] = model.Vaccination{ID: "vac_3", ChildID: "chl_demo", ChildName: "Kevin Mballa", HospitalID: "hos_central", Hospital: "Hôpital Central de Yaoundé", Vaccine: "Penta", DoseNumber: 2, AdministeredAt: now.AddDate(0, -8, 0), NextDueAt: &next}
	d.Reminders["rem_demo"] = model.Reminder{ID: "rem_demo", UserID: "usr_guardian", ChildID: "chl_demo", Kind: "vaccination", Message: "Rappel : 2e dose de Penta pour Kevin dans 12 jours", DueAt: now.AddDate(0, 0, 10), Status: "pending"}

	// ---------- notifications ----------
	d.Notifications["ntf_welcome"] = model.Notification{ID: "ntf_welcome", UserID: "usr_donor", Kind: "system", Title: "Bienvenue sur Hémora", Body: "Merci d'avoir rejoint la communauté des donneurs.", CreatedAt: now.AddDate(0, -8, 0)}
	d.Notifications["ntf_elig"] = model.Notification{ID: "ntf_elig", UserID: "usr_donor", Kind: "eligibility", Title: "Vous êtes éligible au don", Body: "Votre dernier don date de plus de 90 jours. Vous pouvez réserver un créneau.", CreatedAt: now.AddDate(0, 0, -5)}

	seedContent(d, now)
}
