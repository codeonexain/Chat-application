package service

import (
	"context"
	"encoding/json"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

func (s *ChatService) Forward(ctx context.Context, userID, deviceID, sourceMessageID, targetConversationID, clientMessageID string) (domain.Message, error) {
	src, err := s.chat.ByID(ctx, sourceMessageID)
	if err != nil {
		return domain.Message{}, ErrNotFound
	}
	ok, err := s.chat.IsMember(ctx, src.ConversationID, userID)
	if err != nil || !ok {
		return domain.Message{}, ErrForbidden
	}
	fwdID := src.ID
	return s.Send(ctx, SendInput{
		ConversationID:  targetConversationID,
		SenderID:        userID,
		SenderDeviceID:  deviceID,
		ClientMessageID: clientMessageID,
		Body:            src.Body,
		ForwardedFromID: &fwdID,
		MediaID:         src.MediaID,
		MessageType:     src.MessageType,
	})
}

func (s *ChatService) Star(ctx context.Context, userID, messageID string, starred bool) error {
	if starred {
		err := s.chat.StarMessage(ctx, userID, messageID)
		if err == repository.ErrNotFound {
			return ErrNotFound
		}
		return err
	}
	return s.chat.UnstarMessage(ctx, userID, messageID)
}

func (s *ChatService) ListStarred(ctx context.Context, userID string) ([]domain.Message, error) {
	msgs, err := s.chat.ListStarred(ctx, userID, 100)
	if err != nil {
		return nil, err
	}
	return s.enrichMessages(ctx, userID, msgs)
}

func (s *ChatService) PatchConversationPrefs(ctx context.Context, userID, conversationID string, p repository.MemberPrefsPatch) error {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	return s.chat.PatchMemberPrefs(ctx, conversationID, userID, p)
}

func (s *ChatService) ClearChat(ctx context.Context, userID, conversationID string) error {
	msgs, err := s.chat.ListMessages(ctx, conversationID, userID, 0, 1, "")
	if err != nil {
		return err
	}
	// get max seq via list with high after - use last from reverse: query latest
	all, err := s.chat.ListMessages(ctx, conversationID, userID, 0, 100, "")
	if err != nil {
		return err
	}
	var maxSeq int64
	for _, m := range all {
		if m.Seq > maxSeq {
			maxSeq = m.Seq
		}
	}
	_ = msgs
	return s.PatchConversationPrefs(ctx, userID, conversationID, repository.MemberPrefsPatch{
		ClearedBefore: &maxSeq,
	})
}

func (s *ChatService) TouchPresence(ctx context.Context, userID string) {
	_ = s.chat.TouchUserLastSeen(ctx, userID)
	if s.presence != nil {
		_ = s.presence.Heartbeat(ctx, userID)
	}
}

func (s *ChatService) PeerPresence(ctx context.Context, viewerID, peerID string) (domain.PresenceInfo, error) {
	info := domain.PresenceInfo{UserID: peerID}
	if s.presence != nil {
		on, _ := s.presence.IsOnline(ctx, peerID)
		info.Online = on
	}
	if s.privacy != nil {
		priv, err := s.privacy.ByUser(ctx, peerID)
		if err != nil {
			return info, nil
		}
		if priv.LastSeenVisibility == "nobody" {
			return info, nil
		}
		if priv.LastSeenVisibility == "contacts" {
			if id, err := s.chat.FindDirect(ctx, viewerID, peerID); err != nil || id == "" {
				return info, nil
			}
		}
	}
	t, err := s.chat.UserLastSeen(ctx, peerID)
	if err == nil {
		info.LastSeen = t
	}
	return info, nil
}

func (s *ChatService) BroadcastPresence(ctx context.Context, userID string, online bool) {
	_ = s.chat.TouchUserLastSeen(ctx, userID)
	convs, err := s.chat.ListForUser(ctx, userID, true)
	if err != nil {
		return
	}
	seen := map[string]struct{}{}
	targets := make([]string, 0)
	for _, c := range convs {
		members, _ := s.chat.MemberIDs(ctx, c.ID)
		for _, m := range members {
			if m == userID {
				continue
			}
			if _, ok := seen[m]; ok {
				continue
			}
			seen[m] = struct{}{}
			targets = append(targets, m)
		}
	}
	raw, _ := json.Marshal(map[string]any{
		"user_id": userID, "online": online, "at": time.Now().UTC(),
	})
	_ = s.hub.SendToUsers(targets, realtime.Envelope{Type: "presence", Payload: raw})
}

type PollInput struct {
	ConversationID  string
	SenderID        string
	SenderDeviceID  string
	ClientMessageID string
	Question        string
	Options         []string
	Multi           bool
}

func (s *ChatService) CreatePoll(ctx context.Context, in PollInput) (domain.Message, error) {
	if s.polls == nil || strings.TrimSpace(in.Question) == "" || len(in.Options) < 2 || len(in.Options) > 12 {
		return domain.Message{}, ErrValidation
	}
	body := "📊 " + strings.TrimSpace(in.Question)
	msg, err := s.Send(ctx, SendInput{
		ConversationID:  in.ConversationID,
		SenderID:        in.SenderID,
		SenderDeviceID:  in.SenderDeviceID,
		ClientMessageID: in.ClientMessageID,
		Body:            body,
		MessageType:     "text",
	})
	if err != nil {
		return domain.Message{}, err
	}
	opts, err := s.polls.Create(ctx, msg.ID, in.Question, in.Multi, in.Options)
	if err != nil {
		return domain.Message{}, err
	}
	msg.PollOptions = toDomainPollOpts(opts)
	return msg, nil
}

func (s *ChatService) VotePoll(ctx context.Context, userID, messageID, optionID string) error {
	if s.polls == nil {
		return ErrValidation
	}
	msg, err := s.chat.ByID(ctx, messageID)
	if err != nil {
		return ErrNotFound
	}
	ok, err := s.chat.IsMember(ctx, msg.ConversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	if err := s.polls.Vote(ctx, optionID, userID); err != nil {
		return err
	}
	opts, _ := s.polls.OptionsForMessage(ctx, messageID)
	members, _ := s.chat.MemberIDs(ctx, msg.ConversationID)
	raw, _ := json.Marshal(map[string]any{
		"message_id": messageID,
		"options":    toDomainPollOpts(opts),
	})
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "poll.update", Payload: raw})
	return nil
}

func toDomainPollOpts(opts []repository.PollOption) []domain.PollOption {
	out := make([]domain.PollOption, 0, len(opts))
	for _, o := range opts {
		out = append(out, domain.PollOption{ID: o.ID, Label: o.Label, Position: o.Position, Votes: o.Votes})
	}
	return out
}

func (s *ChatService) ListMembers(ctx context.Context, userID, conversationID string) ([]domain.GroupMember, error) {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return nil, ErrForbidden
	}
	return s.chat.ListMembersWithRoles(ctx, conversationID)
}

func (s *ChatService) requireGroup(ctx context.Context, conversationID string) error {
	typ, err := s.chat.ConversationType(ctx, conversationID)
	if err != nil {
		return ErrNotFound
	}
	if typ != string(domain.ConversationGroup) {
		return ErrValidation
	}
	return nil
}

func (s *ChatService) requireAdmin(ctx context.Context, conversationID, actorID string) (string, error) {
	if err := s.requireGroup(ctx, conversationID); err != nil {
		return "", err
	}
	role, err := s.chat.MemberRole(ctx, conversationID, actorID)
	if err != nil || (role != "owner" && role != "admin") {
		return "", ErrForbidden
	}
	return role, nil
}

func (s *ChatService) emitGroupSystem(ctx context.Context, conversationID, actorID, kind string, payload map[string]any) {
	if payload == nil {
		payload = map[string]any{}
	}
	payload["kind"] = kind
	body, _ := json.Marshal(payload)
	msg, err := s.Send(ctx, SendInput{
		ConversationID:  conversationID,
		SenderID:        actorID,
		ClientMessageID: uuid.NewString(), // column is UUID
		Body:            string(body),
		MessageType:     "system",
	})
	if err != nil {
		return
	}
	_ = s.chat.InsertConversationEvent(ctx, conversationID, msg.Seq, kind, body)
	members, _ := s.chat.MemberIDs(ctx, conversationID)
	raw, _ := json.Marshal(map[string]any{
		"conversation_id": conversationID,
		"kind":            kind,
		"payload":         payload,
		"seq":             msg.Seq,
	})
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "group.system", Payload: raw})
}

func (s *ChatService) fanoutGroupMember(ctx context.Context, conversationID, eventType, userID string) {
	members, _ := s.chat.MemberIDs(ctx, conversationID)
	raw, _ := json.Marshal(map[string]any{
		"conversation_id": conversationID,
		"user_id":         userID,
	})
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: eventType, Payload: raw})
}

func (s *ChatService) CreateGroup(ctx context.Context, creatorID, title string, memberIDs []string) (domain.Conversation, error) {
	if title == "" || len(memberIDs) == 0 {
		return domain.Conversation{}, ErrValidation
	}
	if len(memberIDs) > 512 {
		return domain.Conversation{}, ErrValidation
	}
	for _, mid := range memberIDs {
		if mid == creatorID {
			continue
		}
		if blocked, _ := s.isBlockedEither(ctx, creatorID, mid); blocked {
			return domain.Conversation{}, ErrForbidden
		}
	}
	id := uuid.NewString()
	if err := s.chat.CreateGroup(ctx, id, creatorID, title, memberIDs); err != nil {
		return domain.Conversation{}, err
	}
	s.emitGroupSystem(ctx, id, creatorID, "group_created", map[string]any{
		"title": title,
	})
	list, err := s.chat.ListForUser(ctx, creatorID, true)
	if err != nil {
		return domain.Conversation{ID: id, Type: domain.ConversationGroup, Title: title}, nil
	}
	for _, c := range list {
		if c.ID == id {
			return c, nil
		}
	}
	return domain.Conversation{ID: id, Type: domain.ConversationGroup, Title: title}, nil
}

func (s *ChatService) UpdateGroup(ctx context.Context, actorID, conversationID string, p repository.GroupSettingsPatch) error {
	if _, err := s.requireAdmin(ctx, conversationID, actorID); err != nil {
		return err
	}
	if p.Title != nil && strings.TrimSpace(*p.Title) == "" {
		return ErrValidation
	}
	if err := s.chat.PatchGroupSettings(ctx, conversationID, p); err != nil {
		return err
	}
	payload := map[string]any{}
	if p.Title != nil {
		payload["title"] = *p.Title
		s.emitGroupSystem(ctx, conversationID, actorID, "group_renamed", payload)
	}
	if p.Description != nil {
		s.emitGroupSystem(ctx, conversationID, actorID, "group_description", map[string]any{
			"description": *p.Description,
		})
	}
	if p.JoinApprovalRequired != nil {
		s.emitGroupSystem(ctx, conversationID, actorID, "join_approval_changed", map[string]any{
			"join_approval_required": *p.JoinApprovalRequired,
		})
	}
	return nil
}

func (s *ChatService) AddGroupMember(ctx context.Context, actorID, conversationID, userID string) error {
	if _, err := s.requireAdmin(ctx, conversationID, actorID); err != nil {
		return err
	}
	if blocked, _ := s.isBlockedEither(ctx, actorID, userID); blocked {
		return ErrForbidden
	}
	n, _ := s.chat.MemberCount(ctx, conversationID)
	if n >= 512 {
		return ErrValidation
	}
	if err := s.chat.AddMember(ctx, conversationID, userID, "member"); err != nil {
		return err
	}
	s.emitGroupSystem(ctx, conversationID, actorID, "member_joined", map[string]any{
		"user_id": userID,
	})
	s.fanoutGroupMember(ctx, conversationID, "group.member_added", userID)
	return nil
}

func (s *ChatService) RemoveGroupMember(ctx context.Context, actorID, conversationID, userID string) error {
	if err := s.requireGroup(ctx, conversationID); err != nil {
		return err
	}
	role, err := s.chat.MemberRole(ctx, conversationID, actorID)
	if err != nil {
		return ErrForbidden
	}
	if actorID != userID && role != "owner" && role != "admin" {
		return ErrForbidden
	}
	targetRole, err := s.chat.MemberRole(ctx, conversationID, userID)
	if err != nil {
		return ErrNotFound
	}
	if targetRole == "owner" {
		owners, _ := s.chat.CountOwners(ctx, conversationID)
		if owners <= 1 {
			return ErrForbidden
		}
	}
	if role == "admin" && targetRole == "owner" {
		return ErrForbidden
	}
	kind := "member_left"
	if actorID != userID {
		kind = "member_removed"
	}
	// Emit while actor is still a member (self-leave would fail Send otherwise).
	s.emitGroupSystem(ctx, conversationID, actorID, kind, map[string]any{
		"user_id": userID,
	})
	if err := s.chat.RemoveMember(ctx, conversationID, userID); err != nil {
		return err
	}
	s.fanoutGroupMember(ctx, conversationID, "group.member_removed", userID)
	return nil
}

func (s *ChatService) SetMemberRole(ctx context.Context, actorID, conversationID, userID, newRole string) error {
	actorRole, err := s.requireAdmin(ctx, conversationID, actorID)
	if err != nil {
		return err
	}
	if newRole != "admin" && newRole != "member" {
		return ErrValidation
	}
	targetRole, err := s.chat.MemberRole(ctx, conversationID, userID)
	if err != nil {
		return ErrNotFound
	}
	if targetRole == "owner" {
		return ErrForbidden
	}
	if newRole == "admin" && actorRole != "owner" {
		return ErrForbidden
	}
	if err := s.chat.SetMemberRole(ctx, conversationID, userID, newRole); err != nil {
		return err
	}
	s.emitGroupSystem(ctx, conversationID, actorID, "member_role", map[string]any{
		"user_id": userID,
		"role":    newRole,
	})
	return nil
}

func (s *ChatService) TransferOwner(ctx context.Context, actorID, conversationID, newOwnerID string) error {
	if err := s.requireGroup(ctx, conversationID); err != nil {
		return err
	}
	role, err := s.chat.MemberRole(ctx, conversationID, actorID)
	if err != nil || role != "owner" {
		return ErrForbidden
	}
	if _, err := s.chat.MemberRole(ctx, conversationID, newOwnerID); err != nil {
		return ErrNotFound
	}
	if err := s.chat.TransferOwner(ctx, conversationID, actorID, newOwnerID); err != nil {
		return err
	}
	s.emitGroupSystem(ctx, conversationID, actorID, "owner_transferred", map[string]any{
		"from_user_id": actorID,
		"to_user_id":   newOwnerID,
	})
	return nil
}

func (s *ChatService) CreateInviteLink(ctx context.Context, actorID, conversationID string, opts repository.InviteCreateOpts) (repository.GroupInvite, error) {
	if s.groups == nil {
		return repository.GroupInvite{}, ErrUnavailable
	}
	if _, err := s.requireAdmin(ctx, conversationID, actorID); err != nil {
		return repository.GroupInvite{}, err
	}
	return s.groups.CreateInvite(ctx, conversationID, actorID, opts)
}

func (s *ChatService) RevokeInviteLink(ctx context.Context, actorID, conversationID, inviteID string) error {
	if s.groups == nil {
		return ErrUnavailable
	}
	if _, err := s.requireAdmin(ctx, conversationID, actorID); err != nil {
		return err
	}
	if err := s.groups.RevokeInvite(ctx, conversationID, inviteID); err != nil {
		if err == repository.ErrNotFound {
			return ErrNotFound
		}
		return err
	}
	s.emitGroupSystem(ctx, conversationID, actorID, "invite_revoked", map[string]any{
		"invite_id": inviteID,
	})
	return nil
}

func (s *ChatService) ListInviteLinks(ctx context.Context, actorID, conversationID string) ([]repository.GroupInvite, error) {
	if s.groups == nil {
		return nil, ErrUnavailable
	}
	if _, err := s.requireAdmin(ctx, conversationID, actorID); err != nil {
		return nil, err
	}
	return s.groups.ListInvites(ctx, conversationID)
}

func (s *ChatService) JoinViaInvite(ctx context.Context, userID, token string) (string, string, error) {
	if s.groups == nil {
		return "", "", ErrUnavailable
	}
	convID, pending, err := s.groups.RedeemInvite(ctx, token, userID)
	if err != nil {
		if err == repository.ErrNotFound {
			return "", "", ErrNotFound
		}
		return "", "", err
	}
	if pending {
		return convID, "pending", nil
	}
	members, _ := s.chat.MemberIDs(ctx, convID)
	for _, mid := range members {
		if blocked, _ := s.isBlockedEither(ctx, userID, mid); blocked {
			return "", "", ErrForbidden
		}
	}
	n, _ := s.chat.MemberCount(ctx, convID)
	if n >= 512 {
		return "", "", ErrValidation
	}
	if err := s.chat.AddMember(ctx, convID, userID, "member"); err != nil {
		return "", "", err
	}
	actor := userID
	if len(members) > 0 {
		actor = members[0]
	}
	s.emitGroupSystem(ctx, convID, actor, "member_joined", map[string]any{
		"user_id": userID,
	})
	s.fanoutGroupMember(ctx, convID, "group.member_added", userID)
	return convID, "joined", nil
}

func (s *ChatService) ListJoinRequests(ctx context.Context, actorID, conversationID string) ([]string, error) {
	if s.groups == nil {
		return nil, ErrUnavailable
	}
	if _, err := s.requireAdmin(ctx, conversationID, actorID); err != nil {
		return nil, err
	}
	return s.groups.ListJoinRequests(ctx, conversationID)
}

func (s *ChatService) ResolveJoinRequest(ctx context.Context, actorID, conversationID, userID string, approve bool) error {
	if s.groups == nil {
		return ErrUnavailable
	}
	if _, err := s.requireAdmin(ctx, conversationID, actorID); err != nil {
		return err
	}
	status := "rejected"
	if approve {
		status = "approved"
	}
	if err := s.groups.SetJoinRequest(ctx, conversationID, userID, status); err != nil {
		return ErrNotFound
	}
	if !approve {
		return nil
	}
	if blocked, _ := s.isBlockedEither(ctx, actorID, userID); blocked {
		return ErrForbidden
	}
	if err := s.chat.AddMember(ctx, conversationID, userID, "member"); err != nil {
		return err
	}
	s.emitGroupSystem(ctx, conversationID, actorID, "join_approved", map[string]any{
		"user_id": userID,
	})
	s.fanoutGroupMember(ctx, conversationID, "group.member_added", userID)
	return nil
}
