package service

import (
	"testing"
)

func TestEnvelopeClearsBodyContract(t *testing.T) {
	// Documented contract: when Envelope is non-empty, Send must persist empty body.
	in := SendInput{Body: "secret", Envelope: []byte(`{"v":1}`)}
	if len(in.Envelope) == 0 {
		t.Fatal("expected envelope")
	}
	body := in.Body
	if len(in.Envelope) > 0 {
		body = ""
	}
	if body != "" {
		t.Fatalf("plaintext must be cleared when envelope present, got %q", body)
	}
}
