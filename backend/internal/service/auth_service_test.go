package service_test

import (
	"testing"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/service"
)

func TestSignUpSignInRefreshReuse(t *testing.T) {
	s := newStack(t)
	email := "p1_" + uuid.NewString() + "@example.com"
	pass := "password123"

	sess, err := s.auth.SignUp(s.ctx, "Phase One", email, pass, service.DeviceInput{Platform: "test", DeviceName: "unit"})
	if err != nil {
		t.Fatalf("signup: %v", err)
	}
	if sess.Tokens.AccessToken == "" || sess.Tokens.RefreshToken == "" {
		t.Fatal("missing tokens")
	}

	_, err = s.auth.SignUp(s.ctx, "Dup", email, pass, service.DeviceInput{})
	if err != service.ErrEmailTaken {
		t.Fatalf("expected email taken, got %v", err)
	}

	login, err := s.auth.SignIn(s.ctx, email, pass, service.DeviceInput{Platform: "android"})
	if err != nil {
		t.Fatalf("signin: %v", err)
	}

	rotated, err := s.auth.Refresh(s.ctx, login.Tokens.RefreshToken)
	if err != nil {
		t.Fatalf("refresh: %v", err)
	}

	_, err = s.auth.Refresh(s.ctx, login.Tokens.RefreshToken)
	if err != service.ErrUnauthorized {
		t.Fatalf("expected reuse detection, got %v", err)
	}

	_, err = s.auth.Refresh(s.ctx, rotated.Tokens.RefreshToken)
	if err != service.ErrUnauthorized {
		t.Fatalf("expected family revoke, got %v", err)
	}
}

func TestInvalidCredentials(t *testing.T) {
	s := newStack(t)
	_, err := s.auth.SignIn(s.ctx, "nobody_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{})
	if err != service.ErrInvalidCredentials {
		t.Fatalf("got %v", err)
	}
}

func TestProfilePrivacyBlocks(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "Alice", "a_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "Bob", "b_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}

	p, err := s.account.UpdateProfile(s.ctx, a.User.ID, "Alice R", "hello", nil)
	if err != nil || p.DisplayName != "Alice R" {
		t.Fatalf("profile %#v err=%v", p, err)
	}
	priv, err := s.account.GetPrivacy(s.ctx, a.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	priv.ReadReceiptsEnabled = false
	priv.LastSeenVisibility = "nobody"
	priv, err = s.account.UpdatePrivacy(s.ctx, priv)
	if err != nil || priv.ReadReceiptsEnabled {
		t.Fatalf("privacy %#v err=%v", priv, err)
	}

	if err := s.account.Block(s.ctx, a.User.ID, b.User.ID); err != nil {
		t.Fatal(err)
	}
	blocks, err := s.account.ListBlocks(s.ctx, a.User.ID)
	if err != nil || len(blocks) != 1 {
		t.Fatalf("blocks %#v err=%v", blocks, err)
	}
	if err := s.account.Unblock(s.ctx, a.User.ID, b.User.ID); err != nil {
		t.Fatal(err)
	}
}

func TestLogoutAndDelete(t *testing.T) {
	s := newStack(t)
	email := "del_" + uuid.NewString() + "@example.com"
	sess, err := s.auth.SignUp(s.ctx, "Del", email, "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	if err := s.auth.Logout(s.ctx, sess.User.ID, sess.Device.ID); err != nil {
		t.Fatal(err)
	}
	sess2, err := s.auth.SignIn(s.ctx, email, "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	if err := s.auth.DeleteAccount(s.ctx, sess2.User.ID, "password123"); err != nil {
		t.Fatal(err)
	}
	_, err = s.auth.SignIn(s.ctx, email, "password123", service.DeviceInput{})
	if err != service.ErrAccountDisabled {
		t.Fatalf("expected disabled got %v", err)
	}
}
