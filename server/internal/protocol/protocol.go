// Package protocol implements the Hémora wire protocol.
//
// Every frame is a 4-byte big-endian unsigned length followed by a UTF-8
// JSON document (see docs/protocole.md):
//
//	+--------+--------+--------+--------+----------------------+
//	|      length (uint32, big-endian)   |      JSON payload    |
//	+--------+--------+--------+--------+----------------------+
//
// The JSON document is an Envelope. Requests carry a client-generated "id"
// and a "type"; responses echo the "id" and set ok/error; server-initiated
// notifications are envelopes whose "event" field is set instead of "id".
package protocol

import (
	"encoding/json"
	"errors"
)

// Version is the protocol version advertised in every envelope.
const Version = 1

// MaxFrameSize caps the size of a single JSON payload (1 MiB).
const MaxFrameSize = 1 << 20

// Envelope is the unit exchanged over the TCP connection.
type Envelope struct {
	Version int             `json:"v"`
	ID      string          `json:"id,omitempty"`    // request id, echoed by responses
	Event   string          `json:"event,omitempty"` // set on server-initiated pushes
	Type    string          `json:"type,omitempty"`  // request type / response type
	OK      *bool           `json:"ok,omitempty"`    // set on responses
	Error   *Error          `json:"error,omitempty"` // set when ok == false
	Data    json.RawMessage `json:"data,omitempty"`
}

// Error describes a failed request in a machine readable way.
type Error struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

// Error codes shared by every handler.
const (
	CodeBadRequest   = "bad_request"
	CodeUnauthorized = "unauthorized"
	CodeForbidden    = "forbidden"
	CodeNotFound     = "not_found"
	CodeConflict     = "conflict"
	CodeInternal     = "internal"
	CodeUnsupported  = "unsupported"
)

// NewRequest builds a request envelope.
func NewRequest(id, typ string, data any) (*Envelope, error) {
	raw, err := marshal(data)
	if err != nil {
		return nil, err
	}
	return &Envelope{Version: Version, ID: id, Type: typ, Data: raw}, nil
}

// NewResponse builds a successful response envelope.
func NewResponse(id string, data any) *Envelope {
	ok := true
	raw, err := marshal(data)
	if err != nil {
		return NewError(id, CodeInternal, "réponse illisible")
	}
	return &Envelope{Version: Version, ID: id, OK: &ok, Data: raw}
}

// NewError builds a failed response envelope.
func NewError(id, code, message string) *Envelope {
	ok := false
	return &Envelope{Version: Version, ID: id, OK: &ok, Error: &Error{Code: code, Message: message}}
}

// NewEvent builds a server-initiated notification envelope.
func NewEvent(event string, data any) *Envelope {
	raw, err := marshal(data)
	if err != nil {
		return NewEvent(event, nil)
	}
	return &Envelope{Version: Version, Event: event, Data: raw}
}

func marshal(data any) (json.RawMessage, error) {
	if data == nil {
		return nil, nil
	}
	if raw, ok := data.(json.RawMessage); ok {
		return raw, nil
	}
	return json.Marshal(data)
}

// Decode unmarshals the envelope payload into out.
func (e *Envelope) Decode(out any) error {
	if len(e.Data) == 0 {
		return errors.New("message sans données")
	}
	return json.Unmarshal(e.Data, out)
}
