package service

import (
	"context"
	"encoding/json"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/platform/objectstore"
	"github.com/relay/chat/internal/platform/push"
	"github.com/relay/chat/internal/platform/queue"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

const deleteForEveryoneWindow = 15 * time.Minute

type ChatService struct {
	chat     *repository.ChatRepo
	users    *repository.UserRepo
	blocks   *repository.BlockRepo
	privacy  *repository.PrivacyRepo
	polls    *repository.PollRepo
	media    *repository.MediaRepo
	groups   *repository.GroupRepo
	e2eeKeys *repository.E2EERepo
	hub      *realtime.Hub
	presence *realtime.PresenceStore
	bus      *queue.Bus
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

func (s *ChatService) WithPolls(polls *repository.PollRepo) *ChatService {
	s.polls = polls
	return s
}

func (s *ChatService) WithMedia(media *repository.MediaRepo) *ChatService {
	s.media = media
	return s
}

func (s *ChatService) WithBus(bus *queue.Bus) *ChatService {
	s.bus = bus
	return s
}

func (s *ChatService) WithGroups(groups *repository.GroupRepo) *ChatService {
	s.groups = groups
	return s
}

func (s *ChatService) WithE2EEKeys(keys *repository.E2EERepo) *ChatService {
	s.e2eeKeys = keys
	return s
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
		list, err := s.chat.ListForUser(ctx, userID, true)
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
	s.maybeEnableE2EE(ctx, convID, userID, peerID)
	list, _ := s.chat.ListForUser(ctx, userID, true)
	for _, c := range list {
		if c.ID == convID {
			return c, nil
		}
	}
	return domain.Conversation{ID: convID, Type: domain.ConversationDirect}, nil
}

func (s *ChatService) maybeEnableE2EE(ctx context.Context, convID, userA, userB string) {
	if s.e2eeKeys == nil {
		return
	}
	aOK, _ := s.e2eeKeys.UserHasKeys(ctx, userA)
	bOK, _ := s.e2eeKeys.UserHasKeys(ctx, userB)
	if aOK && bOK {
		_ = s.chat.SetE2EERequired(ctx, convID, true)
	}
}

func (s *ChatService) ListConversations(ctx context.Context, userID string) ([]domain.Conversation, error) {
	return s.ListConversationsOpt(ctx, userID, false)
}

func (s *ChatService) ListConversationsOpt(ctx context.Context, userID string, archivedOnly bool) ([]domain.Conversation, error) {
	return s.chat.ListForUser(ctx, userID, archivedOnly)
}

func (s *ChatService) MarkUnread(ctx context.Context, userID, conversationID string) error {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil {
		return err
	}
	if !ok {
		return ErrForbidden
	}
	return s.chat.MarkUnread(ctx, conversationID, userID)
}

func (s *ChatService) SearchMessages(ctx context.Context, userID, query string, limit int) ([]domain.MessageSearchHit, error) {
	return s.chat.SearchMessages(ctx, userID, query, limit)
}

type SendInput struct {
	ConversationID   string
	SenderID         string
	SenderDeviceID   string
	ClientMessageID  string
	Body             string
	Envelope         []byte
	ReplyToID        *string
	ForwardedFromID  *string
	MediaID          *string
	MessageType      string
	ViewOnce         bool
	MentionedUserIDs []string
	LinkPreviewID    *string
}

func (s *ChatService) Send(ctx context.Context, in SendInput) (domain.Message, error) {
	body := strings.TrimSpace(in.Body)
	if in.ClientMessageID == "" {
		return domain.Message{}, ErrValidation
	}
	if in.MediaID == nil && body == "" && len(in.Envelope) == 0 {
		return domain.Message{}, ErrValidation
	}
	if utf8.RuneCountInString(body) > 4000 {
		return domain.Message{}, ErrValidation
	}
	// ADR 0001: when an E2EE envelope is present, never persist plaintext body.
	if len(in.Envelope) > 0 {
		body = ""
	}
	if e2ee, _ := s.chat.IsE2EERequired(ctx, in.ConversationID); e2ee && len(in.Envelope) == 0 && in.MediaID == nil && in.MessageType != "system" {
		return domain.Message{}, ErrValidation
	}
	ok, err := s.chat.IsMember(ctx, in.ConversationID, in.SenderID)
	if err != nil {
		return domain.Message{}, err
	}
	if !ok {
		return domain.Message{}, ErrForbidden
	}
	if in.MediaID != nil {
		if s.media == nil {
			return domain.Message{}, ErrValidation
		}
		m, err := s.media.ByID(ctx, *in.MediaID)
		if err != nil {
			return domain.Message{}, ErrNotFound
		}
		if m.OwnerUserID != in.SenderID {
			return domain.Message{}, ErrForbidden
		}
		if m.Status != "uploaded" && m.Status != "attached" {
			return domain.Message{}, ErrValidation
		}
		max := int64(objectstore.MaxObjectBytes)
		if in.MessageType == "voice" || strings.HasPrefix(strings.ToLower(m.ContentType), "audio/") {
			max = int64(objectstore.MaxVoiceBytes)
		}
		if m.ByteSize > max {
			return domain.Message{}, ErrValidation
		}
	}
	if in.ReplyToID != nil {
		ref, err := s.chat.ByID(ctx, *in.ReplyToID)
		if err != nil || ref.ConversationID != in.ConversationID {
			return domain.Message{}, ErrValidation
		}
	}
	if in.ForwardedFromID != nil {
		if _, err := s.chat.ByID(ctx, *in.ForwardedFromID); err != nil {
			return domain.Message{}, ErrNotFound
		}
	}

	if in.SenderDeviceID != "" {
		if existing, err := s.chat.ByClientID(ctx, in.SenderDeviceID, in.ClientMessageID); err == nil {
			return s.enrichOne(ctx, in.SenderID, existing)
		}
	}

	members, err := s.chat.MemberIDs(ctx, in.ConversationID)
	if err != nil {
		return domain.Message{}, err
	}
	if in.MessageType != "system" {
		for _, mid := range members {
			if mid == in.SenderID {
				continue
			}
			if blocked, _ := s.isBlockedEither(ctx, in.SenderID, mid); blocked {
				return domain.Message{}, ErrForbidden
			}
		}
	}

	mentions := uniqueStrings(in.MentionedUserIDs)
	if len(mentions) > 0 {
		memberSet := map[string]struct{}{}
		for _, mid := range members {
			memberSet[mid] = struct{}{}
		}
		for _, mid := range mentions {
			if _, ok := memberSet[mid]; !ok {
				return domain.Message{}, ErrValidation
			}
		}
	}

	clientID := in.ClientMessageID
	msgType := in.MessageType
	if msgType == "" {
		if in.MediaID != nil {
			msgType = "media"
		} else {
			msgType = "text"
		}
	}
	var devicePtr *string
	if in.SenderDeviceID != "" {
		d := in.SenderDeviceID
		devicePtr = &d
	}
	var expiresAt *time.Time
	if secs, err := s.chat.DisappearingSeconds(ctx, in.ConversationID); err == nil && secs > 0 {
		t := time.Now().UTC().Add(time.Duration(secs) * time.Second)
		expiresAt = &t
	}
	msg := domain.Message{
		ID:               uuid.NewString(),
		ConversationID:   in.ConversationID,
		SenderID:         in.SenderID,
		SenderDeviceID:   devicePtr,
		ClientMessageID:  &clientID,
		Body:             body,
		Envelope:         in.Envelope,
		ReplyToID:        in.ReplyToID,
		ForwardedFromID:  in.ForwardedFromID,
		MediaID:          in.MediaID,
		MessageType:      msgType,
		ViewOnce:         in.ViewOnce,
		ExpiresAt:        expiresAt,
		MentionedUserIDs: mentions,
		LinkPreviewID:    in.LinkPreviewID,
		CreatedAt:        time.Now().UTC(),
	}
	msg, err = s.chat.InsertMessage(ctx, msg)
	if err != nil {
		if existing, err2 := s.chat.ByClientID(ctx, in.SenderDeviceID, in.ClientMessageID); err2 == nil {
			return s.enrichOne(ctx, in.SenderID, existing)
		}
		return domain.Message{}, err
	}
	if in.MediaID != nil && s.media != nil {
		_ = s.media.MarkAttached(ctx, *in.MediaID)
	}

	for _, mid := range members {
		if mid == in.SenderID {
			continue
		}
		_ = s.chat.UpsertDelivery(ctx, msg.ID, mid, domain.DeliverySent)
	}

	msg, _ = s.enrichOne(ctx, in.SenderID, msg)
	msg.DeliveryState = domain.DeliverySent
	raw, _ := json.Marshal(msg)
	_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "message.new", Payload: raw})
	s.notifyOffline(ctx, in.ConversationID, in.SenderID, msg.ID, members)
	return msg, nil
}

func (s *ChatService) notifyOffline(ctx context.Context, conversationID, senderID, messageID string, members []string) {
	if s.bus == nil {
		return
	}
	for _, mid := range members {
		if mid == senderID {
			continue
		}
		if muted, _ := s.chat.IsMuted(ctx, conversationID, mid); muted {
			continue
		}
		if s.privacy != nil {
			priv, err := s.privacy.ByUser(ctx, mid)
			if err == nil && priv.QuietHoursEnabled {
				tz := "UTC"
				if u, err := s.users.ByID(ctx, mid); err == nil && u.Timezone != "" {
					tz = u.Timezone
				}
				if push.InQuietHours(priv, tz, time.Now().UTC()) {
					continue
				}
			}
		}
		online := false
		if s.hub != nil && s.hub.IsOnline(mid) {
			online = true
		}
		if !online && s.presence != nil {
			if on, err := s.presence.IsOnline(ctx, mid); err == nil && on {
				online = true
			}
		}
		if online {
			continue
		}
		// E2EE-safe: never put plaintext message body in push payload.
		payload, _ := json.Marshal(map[string]string{
			"user_id":         mid,
			"conversation_id": conversationID,
			"message_id":      messageID,
			"collapse_key":    conversationID,
			"title":           "Relay",
			"body":            "New message",
		})
		_ = s.bus.Publish(queue.SubjectPushNotify, payload)
	}
}

func (s *ChatService) ListMessages(ctx context.Context, userID, conversationID string, afterSeq int64, limit int) ([]domain.Message, error) {
	return s.ListMessagesQuery(ctx, userID, conversationID, afterSeq, limit, "")
}

func (s *ChatService) ListMessagesQuery(ctx context.Context, userID, conversationID string, afterSeq int64, limit int, query string) ([]domain.Message, error) {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil {
		return nil, err
	}
	if !ok {
		return nil, ErrForbidden
	}
	msgs, err := s.chat.ListMessages(ctx, conversationID, userID, afterSeq, limit, query)
	if err != nil {
		return nil, err
	}
	return s.enrichMessages(ctx, userID, msgs)
}

func (s *ChatService) enrichOne(ctx context.Context, viewerID string, msg domain.Message) (domain.Message, error) {
	out, err := s.enrichMessages(ctx, viewerID, []domain.Message{msg})
	if err != nil || len(out) == 0 {
		return msg, err
	}
	return out[0], nil
}

func (s *ChatService) enrichMessages(ctx context.Context, viewerID string, msgs []domain.Message) ([]domain.Message, error) {
	ids := make([]string, 0, len(msgs))
	senderIDs := make([]string, 0, len(msgs))
	for _, m := range msgs {
		ids = append(ids, m.ID)
		if m.SenderID == viewerID {
			senderIDs = append(senderIDs, m.ID)
		}
	}
	states, err := s.chat.MaxDeliveryStates(ctx, senderIDs, viewerID)
	if err != nil {
		return nil, err
	}
	stars, err := s.chat.StarredIDs(ctx, viewerID, ids)
	if err != nil {
		return nil, err
	}
	reactions, err := s.chat.ReactionsForMessages(ctx, ids)
	if err != nil {
		return nil, err
	}
	for i := range msgs {
		if msgs[i].SenderID == viewerID {
			if st, ok := states[msgs[i].ID]; ok {
				msgs[i].DeliveryState = st
			} else {
				msgs[i].DeliveryState = domain.DeliverySent
			}
		}
		msgs[i].Starred = stars[msgs[i].ID]
		msgs[i].Reactions = reactions[msgs[i].ID]
		if msgs[i].ReplyToID != nil {
			if ref, err := s.chat.ByID(ctx, *msgs[i].ReplyToID); err == nil {
				body := ref.Body
				deleted := ref.DeletedForEveryoneAt != nil
				if deleted {
					body = ""
				}
				msgs[i].ReplyPreview = &domain.ReplyPreview{
					ID: ref.ID, SenderID: ref.SenderID, Body: body, Deleted: deleted,
				}
			}
		}
		if msgs[i].ForwardedFromID != nil {
			msgs[i].Forwarded = true
		}
		if s.polls != nil {
			if opts, err := s.polls.OptionsForMessage(ctx, msgs[i].ID); err == nil && len(opts) > 0 {
				msgs[i].PollOptions = toDomainPollOpts(opts)
			}
		}
	}
	return msgs, nil
}

func (s *ChatService) enrichDelivery(ctx context.Context, viewerID string, msgs []domain.Message) ([]domain.Message, error) {
	return s.enrichMessages(ctx, viewerID, msgs)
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
	if msg.MediaID != nil && s.media != nil {
		if n, err := s.media.RefCount(ctx, *msg.MediaID); err == nil && n == 0 {
			_ = s.media.MarkOrphaned(ctx, *msg.MediaID)
		}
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
	if ids, err := s.chat.ConsumeViewOnce(ctx, conversationID, userID, seq); err == nil && len(ids) > 0 {
		members, _ := s.chat.MemberIDs(ctx, conversationID)
		raw, _ := json.Marshal(map[string]any{"conversation_id": conversationID, "message_ids": ids})
		_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "message.view_once_cleared", Payload: raw})
	}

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
	return s.TypingSet(ctx, userID, conversationID, true)
}

func (s *ChatService) TypingSet(ctx context.Context, userID, conversationID string, active bool) error {
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	if s.presence != nil && active {
		_ = s.presence.SetTyping(ctx, conversationID, userID)
	}
	members, _ := s.chat.MemberIDs(ctx, conversationID)
	raw, _ := json.Marshal(map[string]any{
		"conversation_id": conversationID, "user_id": userID, "active": active,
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
	convs, err := s.chat.ListForUser(ctx, userID, true)
	if err != nil {
		return nil, err
	}
	if limit <= 0 || limit > 50 {
		limit = 50
	}
	batches := make([]map[string]any, 0)
	for _, c := range convs {
		after := since[c.ID]
		msgs, err := s.chat.ListMessages(ctx, c.ID, userID, after, limit, "")
		if err != nil {
			return nil, err
		}
		if len(msgs) == 0 {
			continue
		}
		msgs, err = s.enrichMessages(ctx, userID, msgs)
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

func uniqueStrings(in []string) []string {
	if len(in) == 0 {
		return nil
	}
	seen := make(map[string]struct{}, len(in))
	out := make([]string, 0, len(in))
	for _, s := range in {
		s = strings.TrimSpace(s)
		if s == "" {
			continue
		}
		if _, ok := seen[s]; ok {
			continue
		}
		seen[s] = struct{}{}
		out = append(out, s)
	}
	return out
}
