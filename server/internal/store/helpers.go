package store

import (
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"time"
)

// randomToken returns a URL-safe 128-bit token.
func randomToken() (string, error) {
	buf := make([]byte, 16)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

// StockKey builds the natural key of a stock row.
func StockKey(hospitalID, group, rh string) string {
	return hospitalID + "|" + group + "|" + rh
}

// QRValue builds a short, non-guessable code printed on the hospital poster.
func QRValue(seq int) string {
	buf := make([]byte, 4)
	_, _ = rand.Read(buf)
	return fmt.Sprintf("HEM-%04d-%s", seq, hex.EncodeToString(buf))
}

func nowUTC() time.Time { return time.Now().UTC() }
