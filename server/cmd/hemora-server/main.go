// Command hemora-server starts the Hémora TCP server.
package main

import (
	"context"
	"crypto/tls"
	"log/slog"
	"net"
	"os"
	"os/signal"
	"syscall"

	"hemora/server/internal/auth"
	"hemora/server/internal/config"
	"hemora/server/internal/engine"
	"hemora/server/internal/hub"
	"hemora/server/internal/notify"
	"hemora/server/internal/server"
	"hemora/server/internal/store"
	"hemora/server/internal/tlscert"
)

func main() {
	cfg := config.Load()
	logger := slog.New(slog.NewTextHandler(os.Stdout, &slog.HandlerOptions{Level: cfg.LogLevel}))
	slog.SetDefault(logger)

	// MySQL est la base de référence (docs/modifications-v2.md, D4). Le magasin
	// JSON reste disponible pour travailler hors ligne : HEMORA_DB=json.
	var db *store.DB
	var err error
	if cfg.DBKind == "json" {
		logger.Warn("stockage JSON : la base MySQL n'est pas utilisée")
		db, err = store.Open(cfg.DataPath, cfg.Seed)
	} else {
		db, err = store.OpenMySQL(cfg.DSN, cfg.Seed)
	}
	if err != nil {
		logger.Error("ouverture de la base", "stockage", cfg.DBKind, "err", err)
		os.Exit(1)
	}
	defer func() {
		if err := db.Close(); err != nil {
			logger.Error("fermeture de la base", "err", err)
		}
	}()

	channel := notify.NewDevChannel()
	channel.OnSend = func(m notify.Message) {
		logger.Info("canal simulé", "type", m.Kind, "destinataire", m.To, "message", m.Body)
	}
	h := hub.New()
	eng := engine.New(db, h, channel, engine.Config{
		Tiers: cfg.Tiers, TierWait: cfg.TierWait, SMSAfter: cfg.SMSAfter, Appointment: cfg.Appointment,
	}, logger)

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	eng.Start(ctx)

	var tlsConfig *tls.Config
	if cfg.UseTLS {
		cert, fingerprint, err := tlscert.LoadOrCreate(cfg.CertDir)
		if err != nil {
			logger.Error("certificat TLS", "err", err)
			os.Exit(1)
		}
		tlsConfig = &tls.Config{Certificates: []tls.Certificate{cert}, MinVersion: tls.VersionTLS12}
		logger.Info("TLS activé", "empreinte_sha256", fingerprint, "fichiers", cfg.CertDir)
	} else {
		logger.Warn("TLS désactivé : à ne jamais faire hors démonstration locale")
	}

	srv := server.New(server.Config{Addr: cfg.Addr, DevMode: cfg.DevMode}, db, h, auth.NewOTPStore(), channel, eng, logger)

	logger.Info("Hémora démarre",
		"protocole", "TCP + JSON (longueur 4 octets)",
		"mode_demo", cfg.DevMode,
		"donnees_initiales", cfg.Seed.Description(),
		"stockage", cfg.DBKind,
		"paliers_km", cfg.Tiers,
		"attente_palier", cfg.TierWait.String(),
		"sms_apres", cfg.SMSAfter.String(),
	)
	// Les téléphones du même réseau ont besoin de l'adresse IP du PC : on
	// l'affiche au démarrage, elle se saisit une fois dans les Réglages.
	logServerAddresses(logger, cfg.Addr)

	stats := db.Stats()
	logger.Info("contenu de la base",
		"comptes", stats["users"],
		"donneurs", stats["donors"],
		"hopitaux", stats["hospitals"],
		"demandes", stats["requests"],
		"campagnes", stats["campaigns"],
	)
	if cfg.Seed == store.SeedDemo {
		logger.Info("comptes de démonstration",
			"cliente", "+237690000001",
			"hopital", "+237690000002",
			"seconde_cliente", "+237690000003",
			"hopital_ouest", "+237690000005",
		)
	}
	if cfg.DevMode {
		logger.Info("mode démo : le code SMS est renvoyé dans la réponse auth_request_code et affiché dans les logs")
	}

	if err := srv.ListenAndServe(ctx, tlsConfig); err != nil {
		logger.Error("serveur", "err", err)
	}
	logger.Info("arrêt du serveur")
}

// logServerAddresses rappelle l'adresse d'écoute et, quand le serveur écoute
// sur toutes les interfaces, les IP locales que les autres appareils du même
// réseau peuvent saisir dans les Réglages de l'application. Le serveur accepte
// plusieurs connexions simultanées : chaque appareil ouvre la sienne.
func logServerAddresses(logger *slog.Logger, addr string) {
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		return
	}
	switch host {
	case "", "0.0.0.0", "::":
		// toutes les interfaces : rien à faire, on liste les adresses
	default:
		if ip := net.ParseIP(host); host == "localhost" || (ip != nil && ip.IsLoopback()) {
			logger.Warn("écoute limitée à la boucle locale : les autres appareils ne peuvent pas se connecter", "hote", host)
			return
		}
		logger.Info("écoute sur une seule interface", "hote", host, "port", port)
		return
	}
	ips := lanAddresses()
	if len(ips) == 0 {
		logger.Warn("aucune adresse réseau locale détectée : vérifiez le Wi-Fi ou le câble du PC")
		return
	}
	logger.Info("si un téléphone ne se connecte pas : autoriser ce programme dans le pare-feu Windows (réseau privé)", "port", port)
	for _, ip := range ips {
		logger.Info("accessible aux appareils du même réseau", "hote", ip, "port", port)
	}
}

// lanAddresses liste les adresses IPv4 non locales de la machine.
func lanAddresses() []string {
	out := []string{}
	addrs, err := net.InterfaceAddrs()
	if err != nil {
		return out
	}
	for _, addr := range addrs {
		ipnet, ok := addr.(*net.IPNet)
		if !ok || ipnet.IP.IsLoopback() {
			continue
		}
		if ip4 := ipnet.IP.To4(); ip4 != nil {
			out = append(out, ip4.String())
		}
	}
	return out
}
