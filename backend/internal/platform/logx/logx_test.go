package logx

import "testing"

func TestRedactEmail(t *testing.T) {
	got := redactEmail("alice@example.com")
	if got != "a***@example.com" {
		t.Fatalf("got %q", got)
	}
}
