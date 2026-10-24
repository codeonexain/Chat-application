package service_test

import (
	"testing"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func TestMarkUnreadAndArchiveFilter(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "HomeA", "ha_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "HomeB", "hb_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	msg, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "hello home",
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := s.chat.MarkRead(s.ctx, b.User.ID, conv.ID, msg.Seq); err != nil {
		t.Fatal(err)
	}
	list, err := s.chat.ListConversationsOpt(s.ctx, b.User.ID, false)
	if err != nil {
		t.Fatal(err)
	}
	var unread int64
	for _, c := range list {
		if c.ID == conv.ID {
			unread = c.UnreadCount
			if c.LastMessageType == "" {
				t.Fatal("expected last_message_type")
			}
			if c.LastSenderID != a.User.ID {
				t.Fatalf("last sender %s", c.LastSenderID)
			}
		}
	}
	if unread != 0 {
		t.Fatalf("want 0 unread after read got %d", unread)
	}
	if err := s.chat.MarkUnread(s.ctx, b.User.ID, conv.ID); err != nil {
		t.Fatal(err)
	}
	list, err = s.chat.ListConversationsOpt(s.ctx, b.User.ID, false)
	if err != nil {
		t.Fatal(err)
	}
	unread = 0
	for _, c := range list {
		if c.ID == conv.ID {
			unread = c.UnreadCount
		}
	}
	if unread < 1 {
		t.Fatalf("want unread after mark-unread got %d", unread)
	}

	wantArchived := true
	if err := s.chat.PatchConversationPrefs(s.ctx, b.User.ID, conv.ID, repository.MemberPrefsPatch{Archived: &wantArchived}); err != nil {
		t.Fatal(err)
	}
	active, err := s.chat.ListConversationsOpt(s.ctx, b.User.ID, false)
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range active {
		if c.ID == conv.ID {
			t.Fatal("archived chat should not appear in active list")
		}
	}
	archivedList, err := s.chat.ListConversationsOpt(s.ctx, b.User.ID, true)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, c := range archivedList {
		if c.ID == conv.ID {
			found = true
		}
	}
	if !found {
		t.Fatal("expected conversation in archived list")
	}
}

func TestSearchMessages(t *testing.T) {
	s := newStack(t)
	a, err := s.auth.SignUp(s.ctx, "SearchA", "sa_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "SearchB", "sb_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	needle := "unique-home-search-" + uuid.NewString()
	if _, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "prefix " + needle + " suffix",
	}); err != nil {
		t.Fatal(err)
	}
	hits, err := s.chat.SearchMessages(s.ctx, b.User.ID, needle, 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(hits) != 1 {
		t.Fatalf("want 1 hit got %d", len(hits))
	}
	if hits[0].ConversationID != conv.ID {
		t.Fatalf("conv %s", hits[0].ConversationID)
	}
}
