// Package auth manages the SMS one-time codes, the bearer sessions and the
// PBKDF2 hashing used to lock the donor's test results.
package auth

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"sync"
	"time"
)

// OTP lifetime and attempts.
const (
	CodeTTL      = 5 * time.Minute
	MaxAttempts  = 5
	SessionTTL   = 30 * 24 * time.Hour
	codeLength   = 6
	pbkdf2Rounds = 120_000
)

var (
	ErrCodeUnknown = errors.New("aucun code en attente pour ce numéro")
	ErrCodeExpired = errors.New("code expiré")
	ErrCodeInvalid = errors.New("code incorrect")
	ErrTooManyTry  = errors.New("trop de tentatives, demandez un nouveau code")
)

type pendingCode struct {
	code     string
	expires  time.Time
	attempts int
}

// OTPStore keeps the codes in memory: they are short lived and do not need to
// survive a restart.
type OTPStore struct {
	mu    sync.Mutex
	codes map[string]*pendingCode
	now   func() time.Time
}

func NewOTPStore() *OTPStore {
	return &OTPStore{codes: make(map[string]*pendingCode), now: time.Now}
}

// Issue creates a six-digit code for the phone number.
func (s *OTPStore) Issue(phone string) (string, error) {
	code, err := randomDigits(codeLength)
	if err != nil {
		return "", err
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	s.codes[normalisePhone(phone)] = &pendingCode{code: code, expires: s.now().Add(CodeTTL)}
	return code, nil
}

// Verify consumes the code when it matches.
func (s *OTPStore) Verify(phone, code string) error {
	phone = normalisePhone(phone)
	s.mu.Lock()
	defer s.mu.Unlock()
	pending, ok := s.codes[phone]
	if !ok {
		return ErrCodeUnknown
	}
	if s.now().After(pending.expires) {
		delete(s.codes, phone)
		return ErrCodeExpired
	}
	pending.attempts++
	if pending.attempts > MaxAttempts {
		delete(s.codes, phone)
		return ErrTooManyTry
	}
	if subtle.ConstantTimeCompare([]byte(strings.TrimSpace(code)), []byte(pending.code)) != 1 {
		return ErrCodeInvalid
	}
	delete(s.codes, phone)
	return nil
}

// Peek returns the current code for demo tooling (never used in production).
func (s *OTPStore) Peek(phone string) (string, bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	p, ok := s.codes[normalisePhone(phone)]
	if !ok {
		return "", false
	}
	return p.code, true
}

// NewToken returns a 256-bit opaque session token.
func NewToken() (string, error) {
	buf := make([]byte, 32)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

// NewID returns a short random identifier with the given prefix (usr_, req_…).
func NewID(prefix string) string {
	buf := make([]byte, 9)
	if _, err := rand.Read(buf); err != nil {
		return prefix + strconv.FormatInt(time.Now().UnixNano(), 36)
	}
	return prefix + hex.EncodeToString(buf)
}

// HashPassword derives a salted PBKDF2-HMAC-SHA256 hash. The result is stored
// as "salt:hash" in hexadecimal.
func HashPassword(password string) (string, error) {
	salt := make([]byte, 16)
	if _, err := rand.Read(salt); err != nil {
		return "", err
	}
	hash := pbkdf2([]byte(password), salt, pbkdf2Rounds, 32)
	return hex.EncodeToString(salt) + ":" + hex.EncodeToString(hash), nil
}

// CheckPassword compares a clear password with a stored "salt:hash" value.
func CheckPassword(stored, password string) bool {
	parts := strings.SplitN(stored, ":", 2)
	if len(parts) != 2 {
		return false
	}
	salt, err := hex.DecodeString(parts[0])
	if err != nil {
		return false
	}
	want, err := hex.DecodeString(parts[1])
	if err != nil {
		return false
	}
	got := pbkdf2([]byte(password), salt, pbkdf2Rounds, len(want))
	return subtle.ConstantTimeCompare(got, want) == 1
}

// pbkdf2 implements RFC 8018 with HMAC-SHA256.
func pbkdf2(password, salt []byte, rounds, keyLen int) []byte {
	prf := hmac.New(sha256.New, password)
	hashLen := prf.Size()
	blocks := (keyLen + hashLen - 1) / hashLen
	out := make([]byte, 0, blocks*hashLen)
	for block := 1; block <= blocks; block++ {
		prf.Reset()
		prf.Write(salt)
		var idx [4]byte
		binary.BigEndian.PutUint32(idx[:], uint32(block))
		prf.Write(idx[:])
		u := prf.Sum(nil)
		t := make([]byte, len(u))
		copy(t, u)
		for i := 1; i < rounds; i++ {
			prf.Reset()
			prf.Write(u)
			u = prf.Sum(nil)
			for j := range t {
				t[j] ^= u[j]
			}
		}
		out = append(out, t...)
	}
	return out[:keyLen]
}

func randomDigits(n int) (string, error) {
	buf := make([]byte, n)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	var b strings.Builder
	for _, v := range buf {
		b.WriteByte('0' + v%10)
	}
	return b.String(), nil
}

// normalisePhone keeps digits and a leading plus.
func normalisePhone(phone string) string {
	var b strings.Builder
	for i, r := range phone {
		switch {
		case r >= '0' && r <= '9':
			b.WriteRune(r)
		case r == '+' && i == 0:
			b.WriteRune(r)
		}
	}
	return b.String()
}

// NormalisePhone is the exported version used by handlers.
func NormalisePhone(phone string) string { return normalisePhone(phone) }

// Reference builds a human readable attestation reference.
func Reference(prefix string) string {
	buf := make([]byte, 4)
	_, _ = rand.Read(buf)
	return fmt.Sprintf("%s-%s-%s", prefix, time.Now().Format("2006"), strings.ToUpper(hex.EncodeToString(buf)))
}
