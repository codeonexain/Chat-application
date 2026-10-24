package service_test

import (
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/platform/push"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func TestQuietHoursPrivacyRoundTrip(t *testing.T) {
	s := newStack(t)
	u, err := s.auth.SignUp(s.ctx, "Quiet", "q_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	priv, err := s.account.GetPrivacy(s.ctx, u.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	priv.QuietHoursEnabled = true
	priv.QuietHoursStart = 22 * 60
	priv.QuietHoursEnd = 8 * 60
	got, err := s.account.UpdatePrivacy(s.ctx, priv)
	if err != nil {
		t.Fatal(err)
	}
	if !got.QuietHoursEnabled || got.QuietHoursStart != 22*60 {
		t.Fatalf("%+v", got)
	}
	if !push.InQuietHours(got, "UTC", time.Date(2026, 6, 1, 23, 0, 0, 0, time.UTC)) {
		t.Fatal("expected quiet at 23:00")
	}
}

func TestPushJobRetryToDLQ(t *testing.T) {
	s := newStack(t)
	u, err := s.auth.SignUp(s.ctx, "PushJob", "pj_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	jobs := repository.NewPushJobRepo(s.pool)
	job := push.Job{UserID: u.User.ID, Title: "Relay", Body: "New message", MessageID: uuid.NewString()}
	if err := jobs.Enqueue(s.ctx, u.User.ID, nil, "fcm", job, 0, repository.MaxPushAttempts-1, "temp"); err != nil {
		t.Fatal(err)
	}
	due, err := jobs.ListDue(s.ctx, 10)
	if err != nil || len(due) == 0 {
		t.Fatalf("due %v %v", due, err)
	}
	id := due[0].ID
	if err := jobs.MarkRetryOrDLQ(s.ctx, id, repository.MaxPushAttempts, "still failing", 0); err != nil {
		t.Fatal(err)
	}
	due2, err := jobs.ListDue(s.ctx, 10)
	if err != nil {
		t.Fatal(err)
	}
	for _, j := range due2 {
		if j.ID == id {
			t.Fatal("dlq job should not be due")
		}
	}
}

func TestMuteSkipsIsMuted(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "MuteA", "ma_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "MuteB", "mb_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	until := time.Now().UTC().Add(time.Hour)
	if err := s.chat.PatchConversationPrefs(s.ctx, b.User.ID, conv.ID, repository.MemberPrefsPatch{MutedUntil: &until}); err != nil {
		t.Fatal(err)
	}
	muted, err := repository.NewChatRepo(s.pool).IsMuted(s.ctx, conv.ID, b.User.ID)
	if err != nil || !muted {
		t.Fatalf("want muted got %v %v", muted, err)
	}
}
