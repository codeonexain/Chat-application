package service_test

import (
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/platform/mailer"
	"github.com/relay/chat/internal/platform/token"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func TestEmailOTPSignupAndSignIn(t *testing.T) {
	s := newStack(t)
	otpRepo := repository.NewEmailOTPRepo(s.pool)
	auth := s.auth.WithEmailOTP(otpRepo, mailer.New(nil))
	email := "otp_" + uuid.NewString() + "@example.com"
	code := "123456"

	now := time.Now().UTC()
	if err := otpRepo.Create(s.ctx, repository.EmailOTP{
		ID: uuid.NewString(), Email: email, Purpose: "signup",
		CodeHash: token.HashRefresh(code), ExpiresAt: now.Add(10 * time.Minute), CreatedAt: now,
	}); err != nil {
		t.Fatal(err)
	}
	sess, err := auth.CompleteOTPSignup(s.ctx, "OTP User", email, "password123", code, service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	if sess.User.EmailVerifiedAt == nil {
		t.Fatal("expected verified email")
	}

	signinCode := "654321"
	if err := otpRepo.Create(s.ctx, repository.EmailOTP{
		ID: uuid.NewString(), Email: email, Purpose: "signin",
		CodeHash: token.HashRefresh(signinCode), ExpiresAt: now.Add(10 * time.Minute), CreatedAt: now,
	}); err != nil {
		t.Fatal(err)
	}
	login, err := auth.CompleteOTPSignIn(s.ctx, email, signinCode, service.DeviceInput{Platform: "test", DeviceName: "Other"})
	if err != nil {
		t.Fatal(err)
	}
	if login.User.ID != sess.User.ID {
		t.Fatal("same user expected")
	}
}

func TestChannelCreateFollowPost(t *testing.T) {
	s := newStack(t)
	owner, err := s.auth.SignUp(s.ctx, "Owner", "ch_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	fan, err := s.auth.SignUp(s.ctx, "Fan", "fan_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	svc := service.NewChannelService(repository.NewChannelRepo(s.pool), s.hub)
	handle := "h" + uuid.NewString()[:8]
	c, err := svc.Create(s.ctx, owner.User.ID, "Relay News", handle, "updates")
	if err != nil {
		t.Fatal(err)
	}
	if err := svc.Follow(s.ctx, fan.User.ID, c.ID); err != nil {
		t.Fatal(err)
	}
	p, err := svc.Post(s.ctx, owner.User.ID, c.ID, "hello channel", nil)
	if err != nil || p.Body != "hello channel" {
		t.Fatalf("post: %v %#v", err, p)
	}
	posts, err := svc.ListPosts(s.ctx, c.ID)
	if err != nil || len(posts) != 1 {
		t.Fatalf("list: %v %#v", err, posts)
	}
}
