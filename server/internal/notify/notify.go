// Package notify abstracts the push and SMS channels. In the school version
// everything is logged to the console and kept in a bounded outbox so the
// demonstration can show what would have been sent.
package notify

import (
	"fmt"
	"sync"
	"time"
)

// Channel is the interface a real provider (Twilio, Orange SMS API, FCM…)
// must implement. The in-app notification is always sent through the hub.
type Channel interface {
	SendSMS(phone, message string) error
	SendPush(userID, title, body string) error
}

// Message is one entry of the development outbox.
type Message struct {
	ID     string    `json:"id"`
	Kind   string    `json:"kind"` // sms | push
	To     string    `json:"to"`
	Body   string    `json:"body"`
	SentAt time.Time `json:"sent_at"`
	DryRun bool      `json:"dry_run"`
}

// DevChannel logs messages and keeps the last 200 in memory. Replace it with a
// real provider before any production launch.
type DevChannel struct {
	mu     sync.Mutex
	outbox []Message
	seq    int
	OnSend func(Message)
}

func NewDevChannel() *DevChannel { return &DevChannel{} }

func (d *DevChannel) SendSMS(phone, message string) error {
	d.record(Message{Kind: "sms", To: phone, Body: message})
	return nil
}

func (d *DevChannel) SendPush(userID, title, body string) error {
	d.record(Message{Kind: "push", To: userID, Body: title + " — " + body})
	return nil
}

func (d *DevChannel) record(m Message) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.seq++
	m.ID = fmt.Sprintf("msg_%05d", d.seq)
	m.SentAt = time.Now().UTC()
	m.DryRun = true
	d.outbox = append(d.outbox, m)
	if len(d.outbox) > 200 {
		d.outbox = d.outbox[len(d.outbox)-200:]
	}
	if d.OnSend != nil {
		d.OnSend(m)
	}
}

// Outbox returns a copy of the recent messages, newest first.
func (d *DevChannel) Outbox() []Message {
	d.mu.Lock()
	defer d.mu.Unlock()
	out := make([]Message, len(d.outbox))
	for i, m := range d.outbox {
		out[len(d.outbox)-1-i] = m
	}
	return out
}
