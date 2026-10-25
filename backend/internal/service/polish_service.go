package service

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

type PolishService struct {
	repo     *repository.PolishRepo
	chat     *ChatService
	med      *MediumImpactService
	presence *realtime.PresenceStore
	hub      *realtime.Hub
}

func NewPolishService(
	repo *repository.PolishRepo,
	chat *ChatService,
	med *MediumImpactService,
	presence *realtime.PresenceStore,
	hub *realtime.Hub,
) *PolishService {
	return &PolishService{repo: repo, chat: chat, med: med, presence: presence, hub: hub}
}

func (s *PolishService) SetPrivacy(ctx context.Context, userID, conversationID string, p domain.ConversationPrivacy) (domain.ConversationPrivacy, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationPrivacy{}, ErrForbidden
	}
	p.ConversationID = conversationID
	if p.Restricted {
		p.BlockExport = true
		p.BlockLinkedDevices = true
		p.DisableAI = true
		p.PreventGallerySave = true
	}
	if err := s.repo.UpsertPrivacy(ctx, userID, p); err != nil {
		return domain.ConversationPrivacy{}, err
	}
	p.UpdatedAt = time.Now().UTC()
	return p, nil
}

func (s *PolishService) GetPrivacy(ctx context.Context, userID, conversationID string) (domain.ConversationPrivacy, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationPrivacy{}, ErrForbidden
	}
	return s.repo.GetPrivacy(ctx, conversationID)
}

func (s *PolishService) ThemePresets(ctx context.Context) ([]domain.ThemePreset, error) {
	return s.repo.ListThemePresets(ctx)
}

func (s *PolishService) ApplyTheme(ctx context.Context, userID, conversationID, key string) (domain.ConversationTheme, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationTheme{}, ErrForbidden
	}
	t, err := s.repo.ApplyThemePreset(ctx, userID, conversationID, key)
	if err == repository.ErrNotFound {
		return domain.ConversationTheme{}, ErrNotFound
	}
	return t, err
}

func (s *PolishService) CreateTransfer(ctx context.Context, userID string) (domain.TransferPackage, error) {
	privOK := true
	// Collect conversations + recent messages (lite phone-to-phone package).
	convs, err := s.chat.ListConversations(ctx, userID)
	if err != nil {
		return domain.TransferPackage{}, err
	}
	packs := make([]map[string]any, 0, len(convs))
	for _, c := range convs {
		priv, _ := s.repo.GetPrivacy(ctx, c.ID)
		if priv.BlockExport || priv.Restricted {
			privOK = false
			continue
		}
		msgs, _ := s.chat.ListMessages(ctx, userID, c.ID, 0, 200)
		packs = append(packs, map[string]any{
			"conversation": c,
			"messages":     msgs,
		})
	}
	_ = privOK
	code := randomTransferCode()
	sum := sha256.Sum256([]byte(strings.ToUpper(code)))
	id := uuid.NewString()
	expires := time.Now().UTC().Add(48 * time.Hour)
	payload := map[string]any{
		"format":     "relay-transfer-v1",
		"user_id":    userID,
		"exported_at": time.Now().UTC().Format(time.RFC3339),
		"chats":      packs,
	}
	if err := s.repo.CreateTransfer(ctx, userID, id, hex.EncodeToString(sum[:]), code[:4]+"••••", payload, expires); err != nil {
		return domain.TransferPackage{}, err
	}
	return domain.TransferPackage{
		ID: id, Code: code, CodeHint: code[:4] + "••••", Status: "ready",
		CreatedAt: time.Now().UTC(), ExpiresAt: expires,
	}, nil
}

func (s *PolishService) RedeemTransfer(ctx context.Context, code, deviceLabel string) (domain.TransferPackage, error) {
	code = strings.ToUpper(strings.TrimSpace(code))
	if len(code) < 8 {
		return domain.TransferPackage{}, ErrValidation
	}
	sum := sha256.Sum256([]byte(code))
	exp, err := s.repo.RedeemTransfer(ctx, hex.EncodeToString(sum[:]), deviceLabel)
	if err == repository.ErrNotFound {
		return domain.TransferPackage{}, ErrNotFound
	}
	return exp, err
}

func (s *PolishService) AddHighlight(ctx context.Context, userID, conversationID, messageID, note string) (domain.ConversationHighlight, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ConversationHighlight{}, ErrForbidden
	}
	h := domain.ConversationHighlight{
		ID: uuid.NewString(), ConversationID: conversationID, MessageID: messageID,
		CreatedBy: userID, Note: strings.TrimSpace(note), CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.AddHighlight(ctx, h); err != nil {
		return domain.ConversationHighlight{}, err
	}
	return h, nil
}

func (s *PolishService) ListHighlights(ctx context.Context, userID, conversationID string) ([]domain.ConversationHighlight, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return nil, ErrForbidden
	}
	return s.repo.ListHighlights(ctx, conversationID)
}

func (s *PolishService) RemoveHighlight(ctx context.Context, userID, conversationID, highlightID string) error {
	err := s.repo.RemoveHighlight(ctx, conversationID, highlightID, userID)
	if err == repository.ErrNotFound {
		return ErrNotFound
	}
	return err
}

func (s *PolishService) GroupOnline(ctx context.Context, userID, conversationID string) (domain.GroupOnline, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.GroupOnline{}, ErrForbidden
	}
	members, err := s.chat.chat.MemberIDs(ctx, conversationID)
	if err != nil {
		return domain.GroupOnline{}, err
	}
	online := make([]string, 0)
	for _, m := range members {
		if s.presence != nil {
			if on, _ := s.presence.IsOnline(ctx, m); on {
				online = append(online, m)
			}
		}
	}
	return domain.GroupOnline{
		ConversationID: conversationID,
		OnlineCount:    len(online),
		OnlineUserIDs:  online,
		MemberCount:    len(members),
	}, nil
}

func (s *PolishService) OpenViewOnce(ctx context.Context, userID, messageID string) (map[string]any, error) {
	senderID, conversationID, _, _, viewOnce, _, err := s.med.repo.MessageMeta(ctx, messageID)
	if err == repository.ErrNotFound {
		return nil, ErrNotFound
	}
	if err != nil {
		return nil, err
	}
	if !viewOnce {
		return nil, ErrValidation
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return nil, ErrForbidden
	}
	if userID == senderID {
		return map[string]any{"status": "owner", "message_id": messageID}, nil
	}
	_ = s.repo.RecordViewOnceOpen(ctx, messageID, userID)
	// Clear for viewer after open (consume pattern).
	_ = s.chat.chat.HideMessage(ctx, userID, messageID)
	if s.hub != nil {
		raw, _ := json.Marshal(map[string]string{"message_id": messageID, "viewer_id": userID})
		_ = s.hub.SendToUsers([]string{senderID}, realtime.Envelope{Type: "message.view_once_opened", Payload: raw})
	}
	return map[string]any{"status": "opened", "message_id": messageID, "ephemeral": true}, nil
}

func (s *PolishService) MakeSticker(ctx context.Context, userID, kind, emoji, imageURL string, sourceMediaID *string, frames int) (domain.StickerMakerItem, error) {
	if kind != "static" && kind != "animated" && kind != "avatar" {
		kind = "static"
	}
	if frames < 1 {
		frames = 1
	}
	if kind == "animated" && frames < 2 {
		frames = 8 // synthetic frame count for client animation
	}
	if imageURL == "" && sourceMediaID == nil {
		return domain.StickerMakerItem{}, ErrValidation
	}
	item := domain.StickerMakerItem{
		ID: uuid.NewString(), UserID: userID, Kind: kind,
		SourceMediaID: sourceMediaID, ResultMediaID: sourceMediaID,
		ImageURL: strings.TrimSpace(imageURL), Emoji: strings.TrimSpace(emoji),
		Frames: frames, Status: "ready", CreatedAt: time.Now().UTC(),
	}
	if item.Emoji == "" {
		item.Emoji = "✨"
	}
	if err := s.repo.CreateStickerMaker(ctx, item); err != nil {
		return domain.StickerMakerItem{}, err
	}
	// Also register as user sticker for picker.
	if s.med != nil {
		_, _ = s.med.CreateUserSticker(ctx, userID, item.Emoji, item.ImageURL, sourceMediaID)
	}
	return item, nil
}

func (s *PolishService) ListMakerStickers(ctx context.Context, userID string) ([]domain.StickerMakerItem, error) {
	return s.repo.ListStickerMaker(ctx, userID)
}

func (s *PolishService) PollVoters(ctx context.Context, userID, messageID string) (domain.PollVotersResult, error) {
	_, conversationID, _, _, _, _, err := s.med.repo.MessageMeta(ctx, messageID)
	if err == repository.ErrNotFound {
		return domain.PollVotersResult{}, ErrNotFound
	}
	if err != nil {
		return domain.PollVotersResult{}, err
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.PollVotersResult{}, ErrForbidden
	}
	opts, err := s.repo.PollOptionVoters(ctx, messageID)
	if err != nil {
		return domain.PollVotersResult{}, err
	}
	return domain.PollVotersResult{MessageID: messageID, Options: opts}, nil
}

func (s *PolishService) CreateGroupFromPollOption(ctx context.Context, userID, messageID, optionID, title string) (domain.Conversation, error) {
	voters, err := s.PollVoters(ctx, userID, messageID)
	if err != nil {
		return domain.Conversation{}, err
	}
	var memberIDs []string
	for _, o := range voters.Options {
		if o.OptionID == optionID {
			memberIDs = o.UserIDs
			if title == "" {
				title = fmt.Sprintf("Poll: %s", o.Label)
			}
			break
		}
	}
	if len(memberIDs) < 1 {
		return domain.Conversation{}, ErrValidation
	}
	// Ensure creator included; CreateGroup expects others.
	filtered := make([]string, 0, len(memberIDs))
	for _, id := range memberIDs {
		if id != userID {
			filtered = append(filtered, id)
		}
	}
	if title == "" {
		title = "Poll group"
	}
	return s.chat.CreateGroup(ctx, userID, title, filtered)
}

func (s *PolishService) LeaveRichMissedNote(
	ctx context.Context, userID, callID, kind, body string, mediaID *string, durationMs int, transcript string,
) (domain.MissedCallNote, error) {
	n, err := s.med.LeaveMissedCallNote(ctx, userID, callID, kind, body, mediaID)
	if err != nil {
		return domain.MissedCallNote{}, err
	}
	_ = s.repo.UpdateMissedNoteMeta(ctx, n.ID, durationMs, strings.TrimSpace(transcript))
	n.Body = body
	return n, nil
}

func (s *PolishService) AssertExportAllowed(ctx context.Context, conversationID string) error {
	p, err := s.repo.GetPrivacy(ctx, conversationID)
	if err != nil {
		return err
	}
	if p.Restricted || p.BlockExport {
		return ErrForbidden
	}
	return nil
}

func randomTransferCode() string {
	const alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	b := make([]byte, 10)
	_, _ = rand.Read(b)
	out := make([]byte, 10)
	for i := range b {
		out[i] = alphabet[int(b[i])%len(alphabet)]
	}
	return string(out)
}
