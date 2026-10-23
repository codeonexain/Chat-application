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
	_ = opts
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
	return s.polls.Vote(ctx, optionID, userID)
}

func (s *ChatService) ListMembers(ctx context.Context, userID, conversationID string) ([]string, error) {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return nil, ErrForbidden
	}
	return s.chat.MemberIDs(ctx, conversationID)
}

func (s *ChatService) CreateGroup(ctx context.Context, creatorID, title string, memberIDs []string) (domain.Conversation, error) {
	if title == "" || len(memberIDs) == 0 {
		return domain.Conversation{}, ErrValidation
	}
	if len(memberIDs) > 512 {
		return domain.Conversation{}, ErrValidation
	}
	id := uuid.NewString()
	if err := s.chat.CreateGroup(ctx, id, creatorID, title, memberIDs); err != nil {
		return domain.Conversation{}, err
	}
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

func (s *ChatService) AddGroupMember(ctx context.Context, actorID, conversationID, userID string) error {
	role, err := s.chat.MemberRole(ctx, conversationID, actorID)
	if err != nil || (role != "owner" && role != "admin") {
		return ErrForbidden
	}
	return s.chat.AddMember(ctx, conversationID, userID, "member")
}

func (s *ChatService) RemoveGroupMember(ctx context.Context, actorID, conversationID, userID string) error {
	role, err := s.chat.MemberRole(ctx, conversationID, actorID)
	if err != nil {
		return ErrForbidden
	}
	if actorID != userID && role != "owner" && role != "admin" {
		return ErrForbidden
	}
	return s.chat.RemoveMember(ctx, conversationID, userID)
}
