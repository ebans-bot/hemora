package protocol

import (
	"bytes"
	"encoding/binary"
	"testing"
)

func TestFrameRoundTrip(t *testing.T) {
	var buf bytes.Buffer
	env, err := NewRequest("r1", "ping", map[string]string{"hello": "monde"})
	if err != nil {
		t.Fatal(err)
	}
	if err := WriteFrame(&buf, env); err != nil {
		t.Fatal(err)
	}
	if size := binary.BigEndian.Uint32(buf.Bytes()[:4]); int(size) != buf.Len()-4 {
		t.Fatalf("length prefix = %d, payload = %d", size, buf.Len()-4)
	}
	got, err := ReadFrame(&buf)
	if err != nil {
		t.Fatal(err)
	}
	if got.ID != "r1" || got.Type != "ping" || got.Version != Version {
		t.Fatalf("unexpected envelope: %+v", got)
	}
	var payload map[string]string
	if err := got.Decode(&payload); err != nil {
		t.Fatal(err)
	}
	if payload["hello"] != "monde" {
		t.Fatalf("payload = %v", payload)
	}
}

func TestFrameTooLarge(t *testing.T) {
	var header [4]byte
	binary.BigEndian.PutUint32(header[:], MaxFrameSize+1)
	if _, err := ReadFrame(bytes.NewReader(header[:])); err == nil {
		t.Fatal("expected an error for an oversized frame")
	}
}
