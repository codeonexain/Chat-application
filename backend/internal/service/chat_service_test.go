package service_test

import (
	"crypto/sha256"
	"encoding/hex"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/realtime"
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

func TestDeleteForMeAndEveryone(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "Ada", "dfm_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "Ben", "dfm2_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	msg, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "hide me",
	})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := s.chat.DeleteMessage(s.ctx, b.User.ID, msg.ID, "me"); err != nil {
		t.Fatal(err)
	}
	blist, err := s.chat.ListMessages(s.ctx, b.User.ID, conv.ID, 0, 50)
	if err != nil || len(blist) != 0 {
		t.Fatalf("b should not see hidden msg: %#v err=%v", blist, err)
	}
	alist, err := s.chat.ListMessages(s.ctx, a.User.ID, conv.ID, 0, 50)
	if err != nil || len(alist) != 1 {
		t.Fatalf("a should still see msg: %#v err=%v", alist, err)
	}

	msg2, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "unsend",
	})
	if err != nil {
		t.Fatal(err)
	}
	deleted, err := s.chat.DeleteMessage(s.ctx, a.User.ID, msg2.ID, "everyone")
	if err != nil {
		t.Fatal(err)
	}
	if deleted.DeletedForEveryoneAt == nil || deleted.Body != "" {
		t.Fatalf("expected dfe tombstone %#v", deleted)
	}
	seen, err := s.chat.ListMessages(s.ctx, b.User.ID, conv.ID, 0, 50)
	if err != nil || len(seen) != 1 || seen[0].DeletedForEveryoneAt == nil {
		t.Fatalf("peer should see tombstone %#v err=%v", seen, err)
	}
}

func TestDeliveryAggregationAndReadPrivacy(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "Ada", "rc_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "Ben", "rc2_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	msg, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "ticks",
	})
	if err != nil {
		t.Fatal(err)
	}
	list, err := s.chat.ListMessages(s.ctx, a.User.ID, conv.ID, 0, 50)
	if err != nil || len(list) != 1 || list[0].DeliveryState != "sent" {
		t.Fatalf("want sent %#v err=%v", list, err)
	}
	if err := s.chat.MarkDelivered(s.ctx, b.User.ID, msg.ID); err != nil {
		t.Fatal(err)
	}
	list, err = s.chat.ListMessages(s.ctx, a.User.ID, conv.ID, 0, 50)
	if err != nil || list[0].DeliveryState != "delivered" {
		t.Fatalf("want delivered %#v err=%v", list, err)
	}

	priv, err := s.account.GetPrivacy(s.ctx, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	priv.ReadReceiptsEnabled = false
	if _, err := s.account.UpdatePrivacy(s.ctx, priv); err != nil {
		t.Fatal(err)
	}

	spy := &realtime.Client{ID: "spy-" + a.User.ID, UserID: a.User.ID, Send: make(chan []byte, 8)}
	s.hub.Register(spy)
	time.Sleep(20 * time.Millisecond)

	if err := s.chat.MarkRead(s.ctx, b.User.ID, conv.ID, msg.Seq); err != nil {
		t.Fatal(err)
	}
	select {
	case <-spy.Send:
		t.Fatal("expected no read receipt fan-out when privacy off")
	case <-time.After(80 * time.Millisecond):
	}

	list, err = s.chat.ListMessages(s.ctx, a.User.ID, conv.ID, 0, 50)
	if err != nil || list[0].DeliveryState != "read" {
		t.Fatalf("delivery still advances locally to read %#v err=%v", list, err)
	}

	priv.ReadReceiptsEnabled = true
	if _, err := s.account.UpdatePrivacy(s.ctx, priv); err != nil {
		t.Fatal(err)
	}
	msg3, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "again",
	})
	if err != nil {
		t.Fatal(err)
	}
	// Drain fan-out from the second send before asserting on read receipts.
	deadline := time.After(500 * time.Millisecond)
drain:
	for {
		select {
		case <-spy.Send:
		case <-deadline:
			break drain
		default:
			break drain
		}
	}
	if err := s.chat.MarkRead(s.ctx, b.User.ID, conv.ID, msg3.Seq); err != nil {
		t.Fatal(err)
	}
	gotReceipt := false
	deadline = time.After(800 * time.Millisecond)
	for !gotReceipt {
		select {
		case raw := <-spy.Send:
			if strings.Contains(string(raw), "receipt.update") {
				gotReceipt = true
			}
		case <-deadline:
			t.Fatal("expected read receipt fan-out when privacy on")
		}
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
