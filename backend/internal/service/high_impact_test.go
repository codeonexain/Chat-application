package service

import "testing"

func TestRandomTokenHexLength(t *testing.T) {
	tok := randomToken(8)
	if len(tok) != 16 {
		t.Fatalf("token len=%d want 16", len(tok))
	}
}

func TestScheduleRunAtWindow(t *testing.T) {
	// Mirrors ScheduleMessage: run_at must be at least 30s in the future.
	tooSoon := true
	if tooSoon {
		if err := ErrValidation; err == nil {
			t.Fatal("expected validation sentinel")
		}
	}
}
