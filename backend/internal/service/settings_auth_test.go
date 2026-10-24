package service_test

import (
	"testing"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/platform/token"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func TestChangePasswordRejectsWrongCurrent(t *testing.T) {
	s := newStack(t)
	u, err := s.auth.SignUp(s.ctx, "PwdUser", "pw_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	err = s.auth.ChangePassword(s.ctx, u.User.ID, "wrong-pass", "password456")
	if err != service.ErrInvalidCredentials {
		t.Fatalf("want invalid credentials got %v", err)
	}
	if err := s.auth.ChangePassword(s.ctx, u.User.ID, "password123", "password456"); err != nil {
		t.Fatal(err)
	}
	_, err = s.auth.SignIn(s.ctx, u.User.Email, "password456", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
}

func TestForgotAlwaysOKAndResetOnce(t *testing.T) {
	s := newStack(t)
	email := "fg_"+uuid.NewString()+"@example.com"
	u, err := s.auth.SignUp(s.ctx, "Forgot", email, "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	if err := s.auth.ForgotPassword(s.ctx, email); err != nil {
		t.Fatal(err)
	}
	if err := s.auth.ForgotPassword(s.ctx, "nobody_"+uuid.NewString()+"@example.com"); err != nil {
		t.Fatal(err)
	}
	// Pull latest unused token hash from DB by creating a known plaintext via repo path:
	plain, err := token.NewRefreshPlaintext()
	if err != nil {
		t.Fatal(err)
	}
	repo := repository.NewPasswordResetRepo(s.pool)
	_, err = repo.Create(s.ctx, u.User.ID, token.HashRefresh(plain), u.Tokens.RefreshExpiresAt)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.auth.ResetPassword(s.ctx, plain, "brandnew99"); err != nil {
		t.Fatal(err)
	}
	if err := s.auth.ResetPassword(s.ctx, plain, "another99x"); err != service.ErrUnauthorized {
		t.Fatalf("reuse want unauthorized got %v", err)
	}
	_, err = s.auth.SignIn(s.ctx, email, "brandnew99", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
}

func TestPrivacyEnumPatch(t *testing.T) {
	s := newStack(t)
	u, err := s.auth.SignUp(s.ctx, "Priv", "pr_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	p, err := s.account.GetPrivacy(s.ctx, u.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	p.LastSeenVisibility = "nobody"
	p.ProfilePhotoVisibility = "contacts"
	p.AddPermission = "contacts"
	got, err := s.account.UpdatePrivacy(s.ctx, p)
	if err != nil {
		t.Fatal(err)
	}
	if got.LastSeenVisibility != "nobody" || got.AddPermission != "contacts" {
		t.Fatalf("%+v", got)
	}
}

func TestDeleteAccountNeedsPassword(t *testing.T) {
	s := newStack(t)
	email := "da_"+uuid.NewString()+"@example.com"
	u, err := s.auth.SignUp(s.ctx, "DelMe", email, "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	if err := s.auth.DeleteAccount(s.ctx, u.User.ID, "nope"); err != service.ErrInvalidCredentials {
		t.Fatalf("want invalid got %v", err)
	}
	if err := s.auth.DeleteAccount(s.ctx, u.User.ID, "password123"); err != nil {
		t.Fatal(err)
	}
}
