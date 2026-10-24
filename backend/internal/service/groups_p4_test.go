package service_test

import (
	"encoding/json"
	"testing"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func withGroups(t *testing.T, s *testStack) {
	t.Helper()
	s.chat.WithGroups(repository.NewGroupRepo(s.pool))
}

func TestGroupRolesAndLastOwner(t *testing.T) {
	s := newStack(t)
	withGroups(t, s)
	owner, err := s.auth.SignUp(s.ctx, "Owner", "o_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	admin, err := s.auth.SignUp(s.ctx, "Admin", "a_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	member, err := s.auth.SignUp(s.ctx, "Member", "m_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}

	g, err := s.chat.CreateGroup(s.ctx, owner.User.ID, "P4 Crew", []string{admin.User.ID, member.User.ID})
	if err != nil {
		t.Fatal(err)
	}

	if err := s.chat.SetMemberRole(s.ctx, owner.User.ID, g.ID, admin.User.ID, "admin"); err != nil {
		t.Fatal(err)
	}
	if err := s.chat.SetMemberRole(s.ctx, admin.User.ID, g.ID, member.User.ID, "admin"); err != service.ErrForbidden {
		t.Fatalf("admin promoting admin want forbidden got %v", err)
	}
	if err := s.chat.RemoveGroupMember(s.ctx, owner.User.ID, g.ID, owner.User.ID); err != service.ErrForbidden {
		t.Fatalf("sole owner leave want forbidden got %v", err)
	}
	if err := s.chat.TransferOwner(s.ctx, owner.User.ID, g.ID, admin.User.ID); err != nil {
		t.Fatal(err)
	}
	members, err := s.chat.ListMembers(s.ctx, admin.User.ID, g.ID)
	if err != nil {
		t.Fatal(err)
	}
	roles := map[string]string{}
	for _, m := range members {
		roles[m.UserID] = m.Role
	}
	if roles[admin.User.ID] != "owner" || roles[owner.User.ID] != "admin" {
		t.Fatalf("roles after transfer: %+v", roles)
	}
}

func TestInvitePendingAndJoin(t *testing.T) {
	s := newStack(t)
	withGroups(t, s)
	owner, err := s.auth.SignUp(s.ctx, "Owner2", "o2_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	peer, err := s.auth.SignUp(s.ctx, "Peer2", "p2_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	joiner, err := s.auth.SignUp(s.ctx, "Join", "j_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}

	g, err := s.chat.CreateGroup(s.ctx, owner.User.ID, "Invite Me", []string{peer.User.ID})
	if err != nil {
		t.Fatal(err)
	}
	req := true
	if err := s.chat.UpdateGroup(s.ctx, owner.User.ID, g.ID, repository.GroupSettingsPatch{
		JoinApprovalRequired: &req,
	}); err != nil {
		t.Fatal(err)
	}
	inv, err := s.chat.CreateInviteLink(s.ctx, owner.User.ID, g.ID, repository.InviteCreateOpts{})
	if err != nil {
		t.Fatal(err)
	}
	convID, status, err := s.chat.JoinViaInvite(s.ctx, joiner.User.ID, inv.Token)
	if err != nil {
		t.Fatal(err)
	}
	if convID != g.ID || status != "pending" {
		t.Fatalf("want pending got %s %s", convID, status)
	}
	if err := s.chat.ResolveJoinRequest(s.ctx, owner.User.ID, g.ID, joiner.User.ID, true); err != nil {
		t.Fatal(err)
	}
	members, err := s.chat.ListMembers(s.ctx, owner.User.ID, g.ID)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, m := range members {
		if m.UserID == joiner.User.ID {
			found = true
		}
	}
	if !found {
		t.Fatal("joiner not in members after approve")
	}
}

func TestSystemMessageJSONKind(t *testing.T) {
	s := newStack(t)
	withGroups(t, s)
	owner, err := s.auth.SignUp(s.ctx, "Owner3", "o3_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	peer, err := s.auth.SignUp(s.ctx, "Peer3", "p3_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	g, err := s.chat.CreateGroup(s.ctx, owner.User.ID, "Sys", []string{peer.User.ID})
	if err != nil {
		t.Fatal(err)
	}
	msgs, err := s.chat.ListMessages(s.ctx, owner.User.ID, g.ID, 0, 50)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, m := range msgs {
		if m.MessageType != "system" {
			continue
		}
		var body map[string]any
		if err := json.Unmarshal([]byte(m.Body), &body); err != nil {
			t.Fatalf("system body not json: %q", m.Body)
		}
		if body["kind"] == "group_created" {
			found = true
		}
	}
	if !found {
		t.Fatal("expected group_created system message")
	}
}

func TestMentionsMustBeMembers(t *testing.T) {
	s := newStack(t)
	withGroups(t, s)
	a, err := s.auth.SignUp(s.ctx, "A4", "a4_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "B4", "b4_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	outsider, err := s.auth.SignUp(s.ctx, "Out4", "out4_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	g, err := s.chat.CreateGroup(s.ctx, a.User.ID, "Mentions", []string{b.User.ID})
	if err != nil {
		t.Fatal(err)
	}
	_, err = s.chat.Send(s.ctx, service.SendInput{
		ConversationID:   g.ID,
		SenderID:         a.User.ID,
		SenderDeviceID:   a.Device.ID,
		ClientMessageID:  uuid.NewString(),
		Body:             "hey",
		MentionedUserIDs: []string{outsider.User.ID},
	})
	if err != service.ErrValidation {
		t.Fatalf("want validation got %v", err)
	}
	msg, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID:   g.ID,
		SenderID:         a.User.ID,
		SenderDeviceID:   a.Device.ID,
		ClientMessageID:  uuid.NewString(),
		Body:             "hey @b",
		MentionedUserIDs: []string{b.User.ID},
	})
	if err != nil {
		t.Fatal(err)
	}
	if len(msg.MentionedUserIDs) != 1 || msg.MentionedUserIDs[0] != b.User.ID {
		t.Fatalf("mentions: %+v", msg.MentionedUserIDs)
	}
}
