package store

import (
	"time"

	"hemora/server/internal/model"
)

func addUser(d *Data, u model.User) {
	d.Users[u.ID] = u
	d.UsersByPhone[u.Phone] = u.ID
}

// seedContent fills campaigns, quiz, trainings and epidemic alerts.
func seedContent(d *Data, now time.Time) {
	// ---------- campaigns ----------
	d.Campaigns["cmp_drepano"] = model.Campaign{
		ID: "cmp_drepano", HospitalID: "hos_central", Title: "Dépistage gratuit de la drépanocytose",
		Theme: "Dépistage", Audience: []string{"children", "adults"},
		Description: "Test de dépistage gratuit pour les enfants et les adultes. Résultat remis le jour même, accompagnement en cas de résultat positif.",
		Location:    "Hôpital Central de Yaoundé, bâtiment B", StartsAt: now.AddDate(0, 0, 5).Truncate(time.Hour),
		EndsAt: now.AddDate(0, 0, 7).Truncate(time.Hour), FreeScreening: true, CreatedAt: now.Add(-48 * time.Hour),
	}
	d.Campaigns["cmp_vaccin"] = model.Campaign{
		ID: "cmp_vaccin", HospitalID: "hos_central", Title: "Campagne de vaccination contre la rougeole",
		Theme: "Vaccination", Audience: []string{"infants", "children"},
		Description: "Vaccination gratuite des enfants de 9 mois à 5 ans. Apportez le carnet de vaccination.",
		Location:    "Centre de santé de quartier, Nkolbisson", StartsAt: now.AddDate(0, 0, 8).Truncate(time.Hour),
		EndsAt: now.AddDate(0, 0, 10).Truncate(time.Hour), FreeScreening: true, CreatedAt: now.Add(-24 * time.Hour),
	}
	d.Campaigns["cmp_collecte"] = model.Campaign{
		ID: "cmp_collecte", HospitalID: "hos_bafoussam", Title: "Collecte de sang mobile",
		Theme: "Don de sang", Audience: []string{"all"},
		Description: "Collecte mobile ouverte à tous. Dépistage gratuit offert aux donneurs abonnés au centre.",
		Location:    "Place du marché A, Bafoussam", StartsAt: now.AddDate(0, 0, 12).Truncate(time.Hour),
		EndsAt: now.AddDate(0, 0, 12).Add(8 * time.Hour), FreeScreening: true, CreatedAt: now.Add(-6 * time.Hour),
	}

	// ---------- quiz: don de sang ----------
	addTheme(d, "qzt_blood", "Don de sang et éligibilité", "Qui peut donner, à quel rythme et comment se préparer.")
	bloodQuestions := []struct {
		prompt, explanation string
		options             []string
		correct             int
	}{
		{
			"Quel groupe sanguin est le **donneur universel** de globules rouges ?",
			"Les globules rouges O− peuvent être transfusés à tous les groupes, c'est pourquoi on parle de donneur universel.",
			[]string{"O−", "O+", "AB+", "A+"}, 0,
		},
		{
			"Quel est le **délai minimum** entre deux dons de sang total ?",
			"Un intervalle de 3 mois (environ 90 jours) permet à l'organisme de reconstituer ses réserves de fer.",
			[]string{"2 semaines", "1 mois", "3 mois", "1 an"}, 2,
		},
		{
			"Quel **poids minimum** est généralement demandé pour donner son sang ?",
			"Un poids d'au moins 50 kg est demandé pour protéger le donneur.",
			[]string{"35 kg", "40 kg", "50 kg", "70 kg"}, 2,
		},
		{
			"Avant un don, que faut-il faire ?",
			"Il faut boire de l'eau et manger léger, en évitant les repas très gras et l'alcool.",
			[]string{"Rester à jeun", "Boire de l'eau et manger léger", "Faire un effort intense", "Boire de l'alcool"}, 1,
		},
		{
			"Après le don, quelle précaution est recommandée ?",
			"Buvez abondamment et évitez les efforts intenses et l'alcool pendant 24 heures.",
			[]string{"Reprendre le sport intense immédiatement", "Boire et éviter l'effort pendant 24 h", "Sauter le repas suivant", "Donner à nouveau le lendemain"}, 1,
		},
	}
	addQuestions(d, "qzt_blood", bloodQuestions)

	// ---------- quiz: prévention des épidémies ----------
	addTheme(d, "qzt_epi", "Prévention des épidémies", "Choléra, rougeole, Ebola : les gestes qui protègent.")
	epiQuestions := []struct {
		prompt, explanation string
		options             []string
		correct             int
	}{
		{
			"Le choléra se transmet surtout par…",
			"Le choléra se transmet par l'eau et les aliments contaminés par des matières fécales.",
			[]string{"Piqûres de moustiques", "Eau et aliments contaminés", "Contact avec un animal", "L'air respiré"}, 1,
		},
		{
			"Une personne présente une **diarrhée aqueuse abondante**. Que faire ?",
			"La déshydratation peut tuer en quelques heures : il faut aller immédiatement au centre de santé et boire une solution de réhydratation.",
			[]string{"Attendre 3 jours", "Donner du paracétamol", "Aller immédiatement au centre de santé", "Isoler la personne sans soin"}, 2,
		},
		{
			"Le **lavage des mains** à l'eau et au savon protège contre…",
			"Le lavage des mains réduit fortement les maladies diarrhéiques et respiratoires.",
			[]string{"Uniquement le paludisme", "Plusieurs maladies diarrhéiques et respiratoires", "Rien du tout", "Uniquement la rougeole"}, 1,
		},
		{
			"Comment se transmet la maladie à virus Ebola ?",
			"Ebola se transmet par contact direct avec les fluides corporels d'une personne malade ou décédée.",
			[]string{"Par l'air à distance", "Par l'eau du robinet", "Par contact avec les fluides d'une personne malade", "Par les piqûres de moustiques"}, 2,
		},
		{
			"Un enfant « zéro dose » est un enfant qui…",
			"« Zéro dose » désigne un enfant qui n'a reçu aucun vaccin de routine.",
			[]string{"A reçu tous ses vaccins", "N'a reçu aucun vaccin de routine", "A seulement la vitamine A", "Est guéri de toutes les maladies"}, 1,
		},
	}
	addQuestions(d, "qzt_epi", epiQuestions)

	// ---------- trainings ----------
	d.Trainings["trn_blood"] = model.Training{
		ID: "trn_blood", Title: "Les bases du don de sang", Theme: "Don de sang",
		Description: "Un parcours de 15 minutes pour comprendre l'éligibilité, le déroulé du don et les précautions.",
		Published:   true,
	}
	d.Lessons["lsn_b1"] = model.Lesson{ID: "lsn_b1", TrainingID: "trn_blood", Title: "Qui peut donner ?", Position: 1,
		Body: "Pour donner son sang, il faut être en bonne santé, avoir entre 18 et 65 ans et peser au moins 50 kg. Un entretien confidentiel avec le personnel de santé précède chaque don."}
	d.Lessons["lsn_b2"] = model.Lesson{ID: "lsn_b2", TrainingID: "trn_blood", Title: "Comment se préparer", Position: 2,
		Body: "Buvez de l'eau avant et après le don, mangez léger et évitez l'alcool. Le don dure environ 45 minutes, dont 10 minutes pour le prélèvement."}
	d.Lessons["lsn_b3"] = model.Lesson{ID: "lsn_b3", TrainingID: "trn_blood", Title: "Après le don", Position: 3,
		Body: "Reposez-vous quelques minutes, buvez et évitez les efforts intenses pendant 24 heures. Vous pourrez donner à nouveau après 3 mois."}

	d.Trainings["trn_cholera"] = model.Training{
		ID: "trn_cholera", Title: "Prévenir le choléra au village", Theme: "Épidémies",
		Description: "Reconnaître les signes, réagir vite et protéger la communauté.",
		Published:   true,
	}
	d.Lessons["lsn_c1"] = model.Lesson{ID: "lsn_c1", TrainingID: "trn_cholera", Title: "Reconnaître le choléra", Position: 1,
		Body: "Le choléra provoque une diarrhée aqueuse très abondante, des vomissements et une déshydratation rapide. La personne doit être conduite immédiatement au centre de santé."}
	d.Lessons["lsn_c2"] = model.Lesson{ID: "lsn_c2", TrainingID: "trn_cholera", Title: "L'eau et l'hygiène", Position: 2,
		Body: "Buvez de l'eau traitée, lavez-vous les mains au savon et désinfectez les latrines. Ne partagez pas les ustensiles avec une personne malade."}
	d.Lessons["lsn_c3"] = model.Lesson{ID: "lsn_c3", TrainingID: "trn_cholera", Title: "Alerter les autorités", Position: 3,
		Body: "Plusieurs cas dans un même quartier doivent être signalés au centre de santé ou à la délégation régionale de la santé."}

	d.Attestations["att_demo"] = model.Attestation{
		ID: "att_demo", UserID: "usr_donor", TrainingID: "trn_blood", Training: "Les bases du don de sang",
		Reference: "HEMORA-2026-DEMO0001", IssuedAt: now.AddDate(0, 0, -30),
	}

	// ---------- epidemic alerts ----------
	d.Epidemics["epi_cholera"] = model.EpidemicAlert{
		ID: "epi_cholera", Disease: "Choléra", Zone: "Extrême-Nord", Level: "emergency",
		Title:      "Flambée de choléra dans l'Extrême-Nord",
		Body:       "Plusieurs cas confirmés à Kousséri et dans les villages voisins. Buvez uniquement de l'eau traitée, lavez-vous les mains et consultez immédiatement en cas de diarrhée aqueuse.",
		SourceName: "OMS Afrique", SourceURL: "https://www.afro.who.int/",
		Status: "published", PublishedAt: timePtr(now.AddDate(0, 0, -2)), ValidatedBy: "usr_staff", CreatedAt: now.AddDate(0, 0, -3),
	}
	d.Epidemics["epi_rougeole"] = model.EpidemicAlert{
		ID: "epi_rougeole", Disease: "Rougeole", Zone: "Centre", Level: "warning",
		Title:      "Recrudescence de la rougeole dans le Centre",
		Body:       "Des cas de rougeole ont été signalés dans plusieurs quartiers de Yaoundé. Vérifiez le carnet de vaccination de vos enfants et rattrapez les doses manquantes.",
		SourceName: "Ministère de la Santé publique", SourceURL: "https://www.minsante.cm/",
		Status: "published", PublishedAt: timePtr(now.AddDate(0, 0, -6)), ValidatedBy: "usr_staff", CreatedAt: now.AddDate(0, 0, -7),
	}
	d.Epidemics["epi_mpox"] = model.EpidemicAlert{
		ID: "epi_mpox", Disease: "Mpox", Zone: "Centre", Level: "info",
		Title:      "Surveillance renforcée du mpox",
		Body:       "Africa CDC signale une circulation du mpox dans plusieurs pays de la région. Évitez le contact avec les personnes présentant des lésions cutanées et signalez les cas suspects.",
		SourceName: "Africa CDC", SourceURL: "https://africacdc.org/",
		Status: "pending", CreatedAt: now.Add(-5 * time.Hour),
	}
	d.Epidemics["epi_palu"] = model.EpidemicAlert{
		ID: "epi_palu", Disease: "Paludisme", Zone: "Littoral", Level: "warning",
		Title:      "Montée des cas de paludisme à Douala",
		Body:       "La saison des pluies augmente les cas de paludisme. Dormez sous moustiquaire imprégnée et consultez en cas de fièvre.",
		SourceName: "OMS Afrique", SourceURL: "https://www.afro.who.int/",
		Status: "pending", CreatedAt: now.Add(-2 * time.Hour),
	}
}

func addTheme(d *Data, id, title, desc string) {
	d.QuizThemes[id] = model.QuizTheme{ID: id, Title: title, Description: desc}
}

type seedQuestion struct {
	prompt, explanation string
	options             []string
	correct             int
}

// addQuestions creates a question and its four options with stable ids.
func addQuestions(d *Data, themeID string, questions []struct {
	prompt, explanation string
	options             []string
	correct             int
}) {
	for i, q := range questions {
		prefix := themeID + "_q" + itoa(i+1)
		options := make([]model.QuizOption, 0, len(q.options))
		correctID := ""
		for j, label := range q.options {
			id := prefix + "_o" + itoa(j+1)
			options = append(options, model.QuizOption{ID: id, QuestionID: prefix, Label: label, Position: j + 1})
			if j == q.correct {
				correctID = id
			}
		}
		d.QuizQuestions[prefix] = model.QuizQuestion{
			ID: prefix, ThemeID: themeID, Prompt: q.prompt, Explanation: q.explanation,
			Position: i + 1, Options: options,
		}
		d.QuizCorrect[prefix] = correctID
	}
}

func itoa(n int) string {
	if n < 10 {
		return string(rune('0' + n))
	}
	return string(rune('0'+n/10)) + string(rune('0'+n%10))
}

func timePtr(t time.Time) *time.Time { return &t }
