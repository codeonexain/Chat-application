package token

import (
	"testing"
	"time"
)

func TestAccessRoundTrip(t *testing.T) {
	secret := "test-secret-at-least-32-characters-long"
	raw, _, err := IssueAccess(secret, "u1", "d1", time.Minute)
	if err != nil {
		t.Fatal(err)
	}
	claims, err := ParseAccess(secret, raw)
	if err != nil {
		t.Fatal(err)
	}
	if claims.UserID != "u1" || claims.DeviceID != "d1" {
		t.Fatalf("claims %#v", claims)
	}
}

func TestRefreshHashStable(t *testing.T) {
	a := HashRefresh("abc")
	b := HashRefresh("abc")
	if a != b || a == "" {
		t.Fatal("hash mismatch")
	}
}
