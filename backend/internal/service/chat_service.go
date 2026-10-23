package service

import (
	"context"
	"encoding/json"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

const deleteForEveryoneWindow = 15 * time.Minute

type ChatService struct {
	chat     *repository.ChatRepo
	users    *repository.UserRepo
	blocks   *repository.BlockRepo
	privacy  *repository.PrivacyRepo
	hub      *realtime.Hub
	presence *realtime.PresenceStore
}

func NewChatService(
	chat *repository.ChatRepo,
	users *repository.UserRepo,
	blocks *repository.BlockRepo,
	privacy *repository.PrivacyRepo,
	hub *realtime.Hub,
	presence *realtime.PresenceStore,
) *ChatService {
	return &ChatService{
		chat: chat, users: users, blocks: blocks, privacy: privacy,
		hub: hub, presence: presence,
	}
}

func (s *ChatService) Discover(ctx context.Context, userID string, emailHashes []string) ([]domain.ContactMatch, error) {
	if len(emailHashes) == 0 {
		return []domain.ContactMatch{}, nil
	}
	if len(emailHashes) > 100 {
		return nil, ErrValidation
	}
	matches, err := s.users.ByEmailHashes(ctx, emailHashes, userID)
	if err != nil {
		return nil, err
	}
	for _, m := range matches {
		_ = s.chat.AddContact(ctx, userID, m.UserID)
	}
	return matches, nil
}

func (s *ChatService) EnsureDirect(ctx context.Context, userID, peerID string) (domain.Conversation, error) {
	if userID == peerID {
		return domain.Conversation{}, ErrValidation
	}
	if _, err := s.users.ByID(ctx, peerID); err != nil {
		return domain.Conversation{}, ErrNotFound
	}
	if blocked, _ := s.isBlockedEither(ctx, userID, peerID); blocked {
		return domain.Conversation{}, ErrForbidden
	}
	if id, err := s.chat.FindDirect(ctx, userID, peerID); err == nil {
		list, err := s.chat.ListForUser(ctx, userID)
		if err != nil {
			return domain.Conversation{}, err
		}
		for _, c := range list {
			if c.ID == id {
				return c, nil
			}
		}
		return domain.Conversation{ID: id, Type: domain.ConversationDirect}, nil
	}
	convID := uuid.NewString()
	if err := s.chat.CreateDirect(ctx, convID, userID, peerID); err != nil {
		// race: try find again
		if id, err2 := s.chat.FindDirect(ctx, userID, peerID); err2 == nil {
			return domain.Conversation{ID: id, Type: domain.ConversationDirect}, nil
		}
		return domain.Conversation{}, err
	}
	list, _ := s.chat.ListForUser(ctx, userID)
	for _, c := range list {
		if c.ID == convID {
			return c, nil
		}
	}
	return domain.Conversation{ID: convID, Type: domain.ConversationDirect}, nil
}

func (s *ChatService) ListConversations(ctx context.Context, userID string) ([]domain.Conversation, error) {
	return s.chat.ListForUser(ctx, userID)
}

type SendInput struct {
	ConversationID  string
	SenderID        string
	SenderDeviceID  string
	ClientMessageID string
	Body            string
	ReplyToID       *string
}

func (s *ChatService) Send(ctx context.Context, in SendInput) (domain.Message, error) {
	body := strings.TrimSpace(in.Body)
	if in.ClientMessageID == "" || body == "" {
		return domain.Message{}, ErrValidation
	}
	if utf8.RuneCountInString(body) > 4000 {
		return domain.Message{}, ErrValidation
	}
	ok, err := s.chat.IsMember(ctx, in.ConversationID, in.SenderID)
	if err != nil {
		return domain.Message{}, err
	}
	if !ok {
		return domain.Message{}, ErrForbidden
	}

	if existing, err := s.chat.ByClientID(ctx, in.SenderDeviceID, in.ClientMessageID); err == nil {
		return existing, nil // idempotent
	}

	members, err := s.chat.MemberIDs(ctx, in.ConversationID)
	if err != nil {
		return domain.Message{}, err
	}
	for _, mid := range members {
		if mid == in.SenderID {
			continue
		}
		if blocked, _ := s.isBlockedEither(ctx, in.SenderID, mid); blocked {
			return domain.Message{}, ErrForbidden
		}
	}

	deviceID := in.SenderDeviceID
	clientID := in.ClientMessageID
	msg := domain.Message{
		ID:              uuid.NewString(),
		ConversationID:  in.ConversationID,
		SenderID:        in.SenderID,
		SenderDeviceID:  &deviceID,
		ClientMessageID: &clientID,
		Body:            body,
		ReplyToID:       in.ReplyToID,
		CreatedAt:       time.Now().UTC(),
	}
	msg, err = s.chat.InsertMessage(ctx, msg)
	if err != nil {
		// unique race on client id
		if existing, err2 := s.chat.ByClientID(ctx, in.SenderDeviceID, in.ClientMessageID); err2 == nil {
			return existing, nil
		}
		return domain.Message{}, err
	}

	for _, mid := range members {
		if mid == in.SenderID {
			continue
		}
		_ = s.chat.UpsertDelivery(ctx, msg.ID, mid, domain.DeliverySent)
	}

	raw, _ := json.Marshal(msg)
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "message.new", Payload: raw})
	return msg, nil
}

func (s *ChatService) ListMessages(ctx context.Context, userID, conversationID string, afterSeq int64, limit int) ([]domain.Message, error) {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil {
		return nil, err
	}
	if !ok {
		return nil, ErrForbidden
	}
	msgs, err := s.chat.ListMessages(ctx, conversationID, userID, afterSeq, limit)
	if err != nil {
		return nil, err
	}
	return s.enrichDelivery(ctx, userID, msgs)
}

func (s *ChatService) enrichDelivery(ctx context.Context, viewerID string, msgs []domain.Message) ([]domain.Message, error) {
	ids := make([]string, 0, len(msgs))
	for _, m := range msgs {
		if m.SenderID == viewerID {
			ids = append(ids, m.ID)
		}
	}
	states, err := s.chat.MaxDeliveryStates(ctx, ids, viewerID)
	if err != nil {
		return nil, err
	}
	for i := range msgs {
		if msgs[i].SenderID != viewerID {
			continue
		}
		if st, ok := states[msgs[i].ID]; ok {
			msgs[i].DeliveryState = st
		} else {
			msgs[i].DeliveryState = domain.DeliverySent
		}
	}
	return msgs, nil
}

func (s *ChatService) Edit(ctx context.Context, userID, messageID, body string) (domain.Message, error) {
	body = strings.TrimSpace(body)
	if body == "" || utf8.RuneCountInString(body) > 4000 {
		return domain.Message{}, ErrValidation
	}
	msg, err := s.chat.EditMessage(ctx, messageID, userID, body)
	if err != nil {
		if err == repository.ErrNotFound {
			return domain.Message{}, ErrNotFound
		}
		return domain.Message{}, err
	}
	members, _ := s.chat.MemberIDs(ctx, msg.ConversationID)
	raw, _ := json.Marshal(msg)
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "message.edited", Payload: raw})
	return msg, nil
}

func (s *ChatService) DeleteForEveryone(ctx context.Context, userID, messageID string) (domain.Message, error) {
	msg, err := s.chat.DeleteForEveryone(ctx, messageID, userID, deleteForEveryoneWindow)
	if err != nil {
		if err == repository.ErrNotFound {
			return domain.Message{}, ErrNotFound
		}
		return domain.Message{}, err
	}
	members, _ := s.chat.MemberIDs(ctx, msg.ConversationID)
	raw, _ := json.Marshal(msg)
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "message.deleted", Payload: raw})
	return msg, nil
}

func (s *ChatService) DeleteForMe(ctx context.Context, userID, messageID string) error {
	if err := s.chat.HideMessage(ctx, userID, messageID); err != nil {
		if err == repository.ErrNotFound {
			return ErrNotFound
		}
		return err
	}
	return nil
}

func (s *ChatService) DeleteMessage(ctx context.Context, userID, messageID, scope string) (domain.Message, error) {
	switch strings.ToLower(strings.TrimSpace(scope)) {
	case "", "everyone":
		return s.DeleteForEveryone(ctx, userID, messageID)
	case "me":
		if err := s.DeleteForMe(ctx, userID, messageID); err != nil {
			return domain.Message{}, err
		}
		return domain.Message{ID: messageID}, nil
	default:
		return domain.Message{}, ErrValidation
	}
}

func (s *ChatService) MarkDelivered(ctx context.Context, userID, messageID string) error {
	msg, err := s.chat.ByID(ctx, messageID)
	if err != nil {
		return ErrNotFound
	}
	ok, err := s.chat.IsMember(ctx, msg.ConversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	if err := s.chat.UpsertDelivery(ctx, messageID, userID, domain.DeliveryDelivered); err != nil {
		return err
	}
	raw, _ := json.Marshal(map[string]string{
		"message_id": messageID, "user_id": userID, "state": "delivered",
	})
	_ = s.hub.SendToUsers([]string{msg.SenderID}, realtime.Envelope{Type: "receipt.update", Payload: raw})
	return nil
}

func (s *ChatService) MarkRead(ctx context.Context, userID, conversationID string, seq int64) error {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	if err := s.chat.MarkRead(ctx, conversationID, userID, seq); err != nil {
		return err
	}
	_ = s.chat.MarkDeliveriesRead(ctx, conversationID, userID, seq)

	broadcast := true
	if s.privacy != nil {
		priv, err := s.privacy.ByUser(ctx, userID)
		if err == nil && !priv.ReadReceiptsEnabled {
			broadcast = false
		}
	}
	if !broadcast {
		return nil
	}
	members, _ := s.chat.MemberIDs(ctx, conversationID)
	raw, _ := json.Marshal(map[string]any{
		"conversation_id": conversationID, "user_id": userID, "seq": seq, "state": "read",
	})
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "receipt.update", Payload: raw})
	return nil
}

func (s *ChatService) React(ctx context.Context, userID, messageID, emoji string, add bool) error {
	if emoji == "" || utf8.RuneCountInString(emoji) > 16 {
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
	if add {
		err = s.chat.AddReaction(ctx, messageID, userID, emoji)
	} else {
		err = s.chat.RemoveReaction(ctx, messageID, userID, emoji)
	}
	if err != nil {
		return err
	}
	members, _ := s.chat.MemberIDs(ctx, msg.ConversationID)
	raw, _ := json.Marshal(map[string]any{
		"message_id": messageID, "user_id": userID, "emoji": emoji, "added": add,
	})
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "reaction.update", Payload: raw})
	return nil
}

func (s *ChatService) Typing(ctx context.Context, userID, conversationID string) error {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	if s.presence != nil {
		_ = s.presence.SetTyping(ctx, conversationID, userID)
	}
	members, _ := s.chat.MemberIDs(ctx, conversationID)
	raw, _ := json.Marshal(map[string]string{
		"conversation_id": conversationID, "user_id": userID,
	})
	targets := make([]string, 0, len(members))
	for _, m := range members {
		if m != userID {
			targets = append(targets, m)
		}
	}
	_ = s.hub.SendToUsers(targets, realtime.Envelope{Type: "typing", Payload: raw})
	return nil
}

func (s *ChatService) Sync(ctx context.Context, userID string, since map[string]int64, limit int) (map[string]any, error) {
	convs, err := s.chat.ListForUser(ctx, userID)
	if err != nil {
		return nil, err
	}
	if limit <= 0 || limit > 50 {
		limit = 50
	}
	batches := make([]map[string]any, 0)
	for _, c := range convs {
		after := since[c.ID]
		msgs, err := s.chat.ListMessages(ctx, c.ID, userID, after, limit)
		if err != nil {
			return nil, err
		}
		if len(msgs) == 0 {
			continue
		}
		msgs, err = s.enrichDelivery(ctx, userID, msgs)
		if err != nil {
			return nil, err
		}
		batches = append(batches, map[string]any{
			"conversation": c,
			"messages":     msgs,
		})
	}
	return map[string]any{"batches": batches}, nil
}

func (s *ChatService) isBlockedEither(ctx context.Context, a, b string) (bool, error) {
	list, err := s.blocks.List(ctx, a)
	if err != nil {
		return false, err
	}
	for _, bl := range list {
		if bl.BlockedID == b {
			return true, nil
		}
	}
	list, err = s.blocks.List(ctx, b)
	if err != nil {
		return false, err
	}
	for _, bl := range list {
		if bl.BlockedID == a {
			return true, nil
		}
	}
	return false, nil
}
