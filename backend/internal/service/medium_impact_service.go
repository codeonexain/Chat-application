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

const editMessageWindow = 15 * time.Minute

type MediumImpactService struct {
	repo  *repository.MediumImpactRepo
	chat  *ChatService
	calls *StatusCallService
	hi    *HighImpactService
	hub   *realtime.Hub
}

func NewMediumImpactService(
	repo *repository.MediumImpactRepo,
	chat *ChatService,
	calls *StatusCallService,
	hi *HighImpactService,
	hub *realtime.Hub,
) *MediumImpactService {
	return &MediumImpactService{repo: repo, chat: chat, calls: calls, hi: hi, hub: hub}
}

func (s *MediumImpactService) EditWithHistory(ctx context.Context, userID, messageID, body string) (domain.Message, error) {
	body = strings.TrimSpace(body)
	if body == "" || utf8.RuneCountInString(body) > 4000 {
		return domain.Message{}, ErrValidation
	}
	senderID, conversationID, createdAt, prevBody, _, _, err := s.repo.MessageMeta(ctx, messageID)
	if err == repository.ErrNotFound {
		return domain.Message{}, ErrNotFound
	}
	if err != nil {
		return domain.Message{}, err
	}
	if senderID != userID {
		return domain.Message{}, ErrForbidden
	}
	if time.Since(createdAt) > editMessageWindow {
		return domain.Message{}, ErrValidation
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.Message{}, ErrForbidden
	}
	_ = s.repo.InsertEditHistory(ctx, domain.MessageEditRevision{
		ID: uuid.NewString(), MessageID: messageID, EditorID: userID,
		PreviousBody: prevBody, EditedAt: time.Now().UTC(),
	})
	return s.chat.Edit(ctx, userID, messageID, body)
}

func (s *MediumImpactService) MessageInfo(ctx context.Context, userID, messageID string) (domain.MessageInfo, error) {
	senderID, conversationID, createdAt, _, viewOnce, editedAt, err := s.repo.MessageMeta(ctx, messageID)
	if err == repository.ErrNotFound {
		return domain.MessageInfo{}, ErrNotFound
	}
	if err != nil {
		return domain.MessageInfo{}, err
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.MessageInfo{}, ErrForbidden
	}
	if senderID != userID {
		// Only sender sees full recipient delivery breakdown.
		return domain.MessageInfo{
			MessageID: messageID, CreatedAt: createdAt, EditedAt: editedAt, ViewOnce: viewOnce,
		}, nil
	}
	recs, err := s.repo.MessageRecipients(ctx, messageID)
	if err != nil {
		return domain.MessageInfo{}, err
	}
	edits, _ := s.repo.ListEditHistory(ctx, messageID)
	return domain.MessageInfo{
		MessageID: messageID, CreatedAt: createdAt, EditedAt: editedAt, ViewOnce: viewOnce,
		Recipients: recs, Edits: edits,
	}, nil
}

func (s *MediumImpactService) EditHistory(ctx context.Context, userID, messageID string) ([]domain.MessageEditRevision, error) {
	_, conversationID, _, _, _, _, err := s.repo.MessageMeta(ctx, messageID)
	if err == repository.ErrNotFound {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return nil, ErrForbidden
	}
	return s.repo.ListEditHistory(ctx, messageID)
}

func (s *MediumImpactService) SetTheme(ctx context.Context, userID, conversationID, wallpaperKey, wallpaperURL, bubbleTint string) (domain.ConversationTheme, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationTheme{}, ErrForbidden
	}
	if wallpaperKey == "" {
		wallpaperKey = "default"
	}
	t := domain.ConversationTheme{
		ConversationID: conversationID, WallpaperKey: wallpaperKey,
		WallpaperURL: strings.TrimSpace(wallpaperURL), BubbleTint: strings.TrimSpace(bubbleTint),
		UpdatedAt: time.Now().UTC(),
	}
	if err := s.repo.UpsertTheme(ctx, userID, t); err != nil {
		return domain.ConversationTheme{}, err
	}
	return t, nil
}

func (s *MediumImpactService) GetTheme(ctx context.Context, userID, conversationID string) (domain.ConversationTheme, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationTheme{}, ErrForbidden
	}
	return s.repo.GetTheme(ctx, userID, conversationID)
}

func (s *MediumImpactService) CreateBroadcast(ctx context.Context, userID, name string, memberIDs []string) (domain.BroadcastList, error) {
	name = strings.TrimSpace(name)
	if name == "" || len(memberIDs) == 0 || len(memberIDs) > 256 {
		return domain.BroadcastList{}, ErrValidation
	}
	list := domain.BroadcastList{
		ID: uuid.NewString(), UserID: userID, Name: name,
		CreatedAt: time.Now().UTC(), Members: memberIDs, Count: len(memberIDs),
	}
	if err := s.repo.CreateBroadcast(ctx, list, memberIDs); err != nil {
		return domain.BroadcastList{}, err
	}
	return list, nil
}

func (s *MediumImpactService) ListBroadcasts(ctx context.Context, userID string) ([]domain.BroadcastList, error) {
	return s.repo.ListBroadcasts(ctx, userID)
}

func (s *MediumImpactService) DeleteBroadcast(ctx context.Context, userID, listID string) error {
	return s.repo.DeleteBroadcast(ctx, listID, userID)
}

func (s *MediumImpactService) SendBroadcast(ctx context.Context, userID, listID, body string) (int, error) {
	body = strings.TrimSpace(body)
	if body == "" {
		return 0, ErrValidation
	}
	members, err := s.repo.BroadcastMembers(ctx, listID, userID)
	if err == repository.ErrNotFound {
		return 0, ErrNotFound
	}
	if err != nil {
		return 0, err
	}
	sent := 0
	for _, peer := range members {
		conv, err := s.chat.EnsureDirect(ctx, userID, peer)
		if err != nil {
			continue
		}
		_, err = s.chat.Send(ctx, SendInput{
			ConversationID: conv.ID, SenderID: userID, Body: body,
			MessageType: "text", ClientMessageID: uuid.NewString(),
		})
		if err == nil {
			sent++
		}
	}
	return sent, nil
}

func (s *MediumImpactService) SendLocation(ctx context.Context, userID, conversationID string, lat, lng float64, label string, liveMinutes int, clientMessageID string) (domain.Message, error) {
	if lat < -90 || lat > 90 || lng < -180 || lng > 180 {
		return domain.Message{}, ErrValidation
	}
	payload := domain.LocationPayload{Lat: lat, Lng: lng, Label: strings.TrimSpace(label)}
	msgType := "location"
	if liveMinutes > 0 {
		msgType = "live_location"
		until := time.Now().UTC().Add(time.Duration(liveMinutes) * time.Minute).Format(time.RFC3339)
		payload.LiveUntil = &until
	}
	raw, _ := json.Marshal(payload)
	if clientMessageID == "" {
		clientMessageID = uuid.NewString()
	}
	return s.chat.Send(ctx, SendInput{
		ConversationID: conversationID, SenderID: userID, Body: string(raw),
		MessageType: msgType, ClientMessageID: clientMessageID,
	})
}

func (s *MediumImpactService) SendContact(ctx context.Context, userID, conversationID string, contact domain.ContactPayload, clientMessageID string) (domain.Message, error) {
	contact.Name = strings.TrimSpace(contact.Name)
	if contact.Name == "" {
		return domain.Message{}, ErrValidation
	}
	raw, _ := json.Marshal(contact)
	if clientMessageID == "" {
		clientMessageID = uuid.NewString()
	}
	return s.chat.Send(ctx, SendInput{
		ConversationID: conversationID, SenderID: userID, Body: string(raw),
		MessageType: "contact", ClientMessageID: clientMessageID,
	})
}

func (s *MediumImpactService) SendAlbum(ctx context.Context, userID, conversationID string, mediaIDs []string, caption, clientMessageID string) (domain.Message, error) {
	if len(mediaIDs) == 0 || len(mediaIDs) > 30 {
		return domain.Message{}, ErrValidation
	}
	payload := domain.AlbumPayload{MediaIDs: mediaIDs, Caption: strings.TrimSpace(caption)}
	raw, _ := json.Marshal(payload)
	if clientMessageID == "" {
		clientMessageID = uuid.NewString()
	}
	first := mediaIDs[0]
	return s.chat.Send(ctx, SendInput{
		ConversationID: conversationID, SenderID: userID, Body: string(raw),
		MessageType: "album", MediaID: &first, ClientMessageID: clientMessageID,
	})
}

func (s *MediumImpactService) CreateConvEvent(ctx context.Context, userID, conversationID, title, description string, startsAt time.Time, endsAt *time.Time) (domain.ConversationEvent, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationEvent{}, ErrForbidden
	}
	title = strings.TrimSpace(title)
	if title == "" || startsAt.Before(time.Now().UTC()) {
		return domain.ConversationEvent{}, ErrValidation
	}
	e := domain.ConversationEvent{
		ID: uuid.NewString(), ConversationID: conversationID, CreatorID: userID,
		Title: title, Description: strings.TrimSpace(description),
		StartsAt: startsAt.UTC(), EndsAt: endsAt, CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateConvEvent(ctx, e); err != nil {
		return domain.ConversationEvent{}, err
	}
	return e, nil
}

func (s *MediumImpactService) ListConvEvents(ctx context.Context, userID, conversationID string) ([]domain.ConversationEvent, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return nil, ErrForbidden
	}
	return s.repo.ListConvEvents(ctx, conversationID, userID)
}

func (s *MediumImpactService) RSVPConvEvent(ctx context.Context, userID, eventID, response string, plusOnes int) error {
	if response != "going" && response != "maybe" && response != "cant" {
		return ErrValidation
	}
	if plusOnes < 0 || plusOnes > 10 {
		return ErrValidation
	}
	return s.repo.RSVPConvEvent(ctx, eventID, userID, response, plusOnes)
}

func (s *MediumImpactService) LeaveMissedCallNote(ctx context.Context, userID, callID, kind, body string, mediaID *string) (domain.MissedCallNote, error) {
	if kind != "voice" && kind != "video" {
		return domain.MissedCallNote{}, ErrValidation
	}
	call, err := s.calls.repo.ByCallID(ctx, callID)
	if err != nil {
		return domain.MissedCallNote{}, ErrNotFound
	}
	if call.CallerID != userID && call.CalleeID != userID {
		return domain.MissedCallNote{}, ErrForbidden
	}
	n := domain.MissedCallNote{
		ID: uuid.NewString(), CallID: callID, SenderID: userID, Kind: kind,
		MediaID: mediaID, Body: strings.TrimSpace(body), CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateMissedCallNote(ctx, n); err != nil {
		return domain.MissedCallNote{}, err
	}
	peer := call.CalleeID
	if peer == userID {
		peer = call.CallerID
	}
	if s.hub != nil {
		raw, _ := json.Marshal(n)
		_ = s.hub.SendToUsers([]string{peer}, realtime.Envelope{Type: "call.missed_note", Payload: raw})
	}
	return n, nil
}

func (s *MediumImpactService) ListMissedCallNotes(ctx context.Context, userID, callID string) ([]domain.MissedCallNote, error) {
	call, err := s.calls.repo.ByCallID(ctx, callID)
	if err != nil {
		return nil, ErrNotFound
	}
	if call.CallerID != userID && call.CalleeID != userID {
		return nil, ErrForbidden
	}
	return s.repo.ListMissedCallNotes(ctx, callID)
}

func (s *MediumImpactService) NotifyCallLinkJoin(ctx context.Context, userID, token string) (domain.CallSession, error) {
	c, err := s.hi.JoinCallLink(ctx, userID, token)
	if err != nil {
		return domain.CallSession{}, err
	}
	_ = s.repo.LogCallLinkJoin(ctx, uuid.NewString(), c.ID, userID)
	if s.hub != nil {
		raw, _ := json.Marshal(map[string]string{
			"call_id": c.ID, "user_id": userID, "event": "joined",
		})
		_ = s.hub.SendToUsers([]string{c.CallerID}, realtime.Envelope{Type: "call.link_join", Payload: raw})
	}
	return c, nil
}

func (s *MediumImpactService) CreateUserSticker(ctx context.Context, userID, emoji, imageURL string, mediaID *string) (domain.UserSticker, error) {
	st := domain.UserSticker{
		ID: uuid.NewString(), UserID: userID, Emoji: strings.TrimSpace(emoji),
		MediaID: mediaID, ImageURL: strings.TrimSpace(imageURL), CreatedAt: time.Now().UTC(),
	}
	if st.ImageURL == "" && mediaID == nil {
		return domain.UserSticker{}, ErrValidation
	}
	if err := s.repo.CreateUserSticker(ctx, st); err != nil {
		return domain.UserSticker{}, err
	}
	return st, nil
}

func (s *MediumImpactService) ListUserStickers(ctx context.Context, userID string) ([]domain.UserSticker, error) {
	return s.repo.ListUserStickers(ctx, userID)
}

func (s *MediumImpactService) SuggestStickers(ctx context.Context, emoji string) ([]domain.Sticker, error) {
	emoji = strings.TrimSpace(emoji)
	if emoji == "" {
		return nil, ErrValidation
	}
	return s.repo.SuggestStickersByEmoji(ctx, emoji)
}

func (s *MediumImpactService) Storage(ctx context.Context, userID, conversationID string) (domain.ConversationStorage, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationStorage{}, ErrForbidden
	}
	return s.repo.ConversationStorage(ctx, conversationID)
}

func (s *MediumImpactService) ExportChat(ctx context.Context, userID, conversationID string) (domain.ChatExport, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ChatExport{}, ErrForbidden
	}
	msgs, err := s.chat.ListMessages(ctx, userID, conversationID, 0, 500)
	if err != nil {
		return domain.ChatExport{}, err
	}
	payload := map[string]any{
		"user_id":         userID,
		"conversation_id": conversationID,
		"exported_at":     time.Now().UTC().Format(time.RFC3339),
		"messages":        msgs,
		"format":          "relay-chat-export-v1",
	}
	exp := domain.ChatExport{
		ID: uuid.NewString(), ConversationID: conversationID,
		Status: "ready", CreatedAt: time.Now().UTC(), Payload: payload,
	}
	if err := s.repo.SaveChatExport(ctx, userID, exp); err != nil {
		return domain.ChatExport{}, err
	}
	return exp, nil
}

func (s *MediumImpactService) GetExport(ctx context.Context, userID, exportID string) (domain.ChatExport, error) {
	exp, err := s.repo.GetChatExport(ctx, exportID, userID)
	if err == repository.ErrNotFound {
		return domain.ChatExport{}, ErrNotFound
	}
	return exp, err
}
