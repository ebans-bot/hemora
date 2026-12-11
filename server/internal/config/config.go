// Package config loads the server settings from environment variables.
package config

import (
	"log/slog"
	"os"
	"strconv"
	"strings"
	"time"

	"hemora/server/internal/store"
)

// DefaultDSN est la chaîne de connexion de développement local (WampServer).
// Le compte hemora_app ne peut que lire et écrire les données : aucun DDL. En
// production, HEMORA_DSN doit pointer vers une base dédiée avec ses propres
// identifiants, jamais ce compte de démonstration.
const DefaultDSN = "hemora_app:hemora_dev@tcp(127.0.0.1:3306)/hemora?parseTime=true&loc=UTC&charset=utf8mb4"

type Config struct {
	Addr        string
	DBKind      string // mysql (défaut) ou json
	DSN         string
	DataPath    string
	CertDir     string
	DevMode     bool
	UseTLS      bool
	Seed        store.SeedMode
	Tiers       []float64
	TierWait    time.Duration
	SMSAfter    time.Duration
	Appointment time.Duration
	LogLevel    slog.Level
}

// Load reads HEMORA_* variables and falls back to demo-friendly defaults.
func Load() Config {
	dev := envBool("HEMORA_DEV", true)
	cfg := Config{
		Addr:     env("HEMORA_ADDR", ":8000"),
		DBKind:   strings.ToLower(env("HEMORA_DB", "mysql")),
		DSN:      env("HEMORA_DSN", DefaultDSN),
		DataPath: env("HEMORA_DATA", "data/hemora.json"),
		CertDir:  env("HEMORA_CERT_DIR", "certs"),
		DevMode:  dev,
		UseTLS:   envBool("HEMORA_TLS", true),
		Seed:     store.ParseSeedMode(env("HEMORA_SEED", string(store.SeedNone))),
		Tiers:    envFloats("HEMORA_TIERS", []float64{5, 10, 20}),
		LogLevel: slog.LevelInfo,
	}
	if dev {
		cfg.TierWait = envDuration("HEMORA_TIER_WAIT", 60*time.Second)
		cfg.SMSAfter = envDuration("HEMORA_SMS_AFTER", 25*time.Second)
		cfg.Appointment = envDuration("HEMORA_APPOINTMENT_REMINDER", 24*time.Hour)
	} else {
		cfg.TierWait = envDuration("HEMORA_TIER_WAIT", 10*time.Minute)
		cfg.SMSAfter = envDuration("HEMORA_SMS_AFTER", 4*time.Minute)
		cfg.Appointment = envDuration("HEMORA_APPOINTMENT_REMINDER", 24*time.Hour)
	}
	switch strings.ToLower(env("HEMORA_LOG", "info")) {
	case "debug":
		cfg.LogLevel = slog.LevelDebug
	case "warn":
		cfg.LogLevel = slog.LevelWarn
	case "error":
		cfg.LogLevel = slog.LevelError
	}
	return cfg
}

func env(key, fallback string) string {
	if v, ok := os.LookupEnv(key); ok && v != "" {
		return v
	}
	return fallback
}

func envBool(key string, fallback bool) bool {
	v, ok := os.LookupEnv(key)
	if !ok || v == "" {
		return fallback
	}
	b, err := strconv.ParseBool(v)
	if err != nil {
		return fallback
	}
	return b
}

func envDuration(key string, fallback time.Duration) time.Duration {
	v, ok := os.LookupEnv(key)
	if !ok || v == "" {
		return fallback
	}
	d, err := time.ParseDuration(v)
	if err != nil {
		return fallback
	}
	return d
}

func envFloats(key string, fallback []float64) []float64 {
	v, ok := os.LookupEnv(key)
	if !ok || v == "" {
		return fallback
	}
	parts := strings.Split(v, ",")
	out := make([]float64, 0, len(parts))
	for _, p := range parts {
		f, err := strconv.ParseFloat(strings.TrimSpace(p), 64)
		if err == nil && f > 0 {
			out = append(out, f)
		}
	}
	if len(out) == 0 {
		return fallback
	}
	return out
}
