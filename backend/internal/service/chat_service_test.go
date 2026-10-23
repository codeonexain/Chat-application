package service_test

import (
	"crypto/sha256"
	"encoding/hex"
	"strings"
	"testing"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/service"
)

func TestDirectMessageIdempotentAndSync(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "Ada", "ca_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "Ben", "cb_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}

	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	clientID := uuid.NewString()
	msg1, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: clientID, Body: "hello",
	})
	if err != nil {
		t.Fatal(err)
	}
	msg2, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: clientID, Body: "hello",
	})
	if err != nil {
		t.Fatal(err)
	}
	if msg1.ID != msg2.ID || msg1.Seq != msg2.Seq {
		t.Fatalf("idempotency failed")
	}

	list, err := s.chat.ListMessages(s.ctx, b.User.ID, conv.ID, 0, 50)
	if err != nil || len(list) != 1 {
		t.Fatalf("list %#v err=%v", list, err)
	}

	if err := s.chat.MarkDelivered(s.ctx, b.User.ID, msg1.ID); err != nil {
		t.Fatal(err)
	}
	if err := s.chat.MarkRead(s.ctx, b.User.ID, conv.ID, msg1.Seq); err != nil {
		t.Fatal(err)
	}

	sync, err := s.chat.Sync(s.ctx, b.User.ID, map[string]int64{}, 50)
	if err != nil {
		t.Fatal(err)
	}
	batches, _ := sync["batches"].([]map[string]any)
	if batches == nil {
		// type from JSON-ish map may be []any
		if raw, ok := sync["batches"].([]any); !ok || len(raw) == 0 {
			t.Fatalf("sync empty %#v", sync)
		}
	}
}

func TestDiscoverByEmailHash(t *testing.T) {
	s := newStack(t)
	email := "find_" + uuid.NewString() + "@example.com"
	u, err := s.auth.SignUp(s.ctx, "FindMe", email, "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	seeker, err := s.auth.SignUp(s.ctx, "Seeker", "seek_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256([]byte(strings.ToLower(email)))
	hash := hex.EncodeToString(sum[:])
	matches, err := s.chat.Discover(s.ctx, seeker.User.ID, []string{hash})
	if err != nil {
		t.Fatal(err)
	}
	if len(matches) != 1 || matches[0].UserID != u.User.ID {
		t.Fatalf("matches %#v", matches)
	}
}

func TestBlockPreventsMessage(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "Ann", "ba_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "Bob", "bb_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.account.Block(s.ctx, b.User.ID, a.User.ID); err != nil {
		t.Fatal(err)
	}
	_, err = s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "blocked?",
	})
	if err != service.ErrForbidden {
		t.Fatalf("expected forbidden got %v", err)
	}
}
