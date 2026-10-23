package service

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"path"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

type MediaService struct {
	media  *repository.MediaRepo
	chat   *ChatService
	base   string // public media base URL prefix
	logger *slog.Logger
}

func NewMediaService(media *repository.MediaRepo, chat *ChatService, publicBase string, logger *slog.Logger) *MediaService {
	return &MediaService{media: media, chat: chat, base: strings.TrimRight(publicBase, "/"), logger: logger}
}

func (s *MediaService) CreateUpload(ctx context.Context, userID, contentType string) (domain.MediaObject, error) {
	if contentType == "" {
		return domain.MediaObject{}, ErrValidation
	}
	id := uuid.NewString()
	key := path.Join("media", userID, id)
	m := repository.NewPendingMedia(id, userID, contentType, key)
	if err := s.media.Create(ctx, m); err != nil {
		return domain.MediaObject{}, err
	}
	// Local/dev: client PUTs to API complete endpoint; upload_url is a placeholder path.
	m.UploadURL = fmt.Sprintf("%s/v1/media/%s/upload", s.base, id)
	return m, nil
}

func (s *MediaService) Complete(ctx context.Context, userID, mediaID string, byteSize int64) (domain.MediaObject, error) {
	if err := s.media.MarkUploaded(ctx, mediaID, userID, byteSize); err != nil {
		if err == repository.ErrNotFound {
			return domain.MediaObject{}, ErrNotFound
		}
		return domain.MediaObject{}, err
	}
	m, err := s.media.ByID(ctx, mediaID)
	if err != nil {
		return domain.MediaObject{}, ErrNotFound
	}
	m.DownloadURL = fmt.Sprintf("%s/v1/media/%s", s.base, mediaID)
	return m, nil
}

func (s *MediaService) Get(ctx context.Context, userID, mediaID string) (domain.MediaObject, error) {
	m, err := s.media.ByID(ctx, mediaID)
	if err != nil {
		return domain.MediaObject{}, ErrNotFound
	}
	m.DownloadURL = fmt.Sprintf("%s/v1/media/%s", s.base, mediaID)
	return m, nil
}

type PushService struct {
	push   *repository.PushRepo
	logger *slog.Logger
}

func NewPushService(push *repository.PushRepo, logger *slog.Logger) *PushService {
	return &PushService{push: push, logger: logger}
}

func (s *PushService) Register(ctx context.Context, deviceID, provider, token string) error {
	provider = strings.ToLower(provider)
	if token == "" || (provider != "fcm" && provider != "apns" && provider != "web") {
		return ErrValidation
	}
	return s.push.Upsert(ctx, deviceID, provider, token)
}

func (s *PushService) Unregister(ctx context.Context, deviceID string) error {
	return s.push.Delete(ctx, deviceID)
}

func (s *PushService) NotifyUsers(ctx context.Context, userIDs []string, title, body string) {
	tokens, err := s.push.TokensForUsers(ctx, userIDs)
	if err != nil || s.logger == nil {
		return
	}
	for _, t := range tokens {
		s.logger.Info("push.dispatch", "provider", t.Provider, "user_id", t.UserID, "title", title, "body", body)
	}
}

type E2EEService struct {
	keys *repository.E2EERepo
}

func NewE2EEService(keys *repository.E2EERepo) *E2EEService {
	return &E2EEService{keys: keys}
}

func (s *E2EEService) PutBundle(ctx context.Context, userID, deviceID string, b domain.DeviceKeyBundle) error {
	b.DeviceID = deviceID
	if b.IdentityKey == "" || b.SignedPrekey == "" {
		return ErrValidation
	}
	return s.keys.UpsertBundle(ctx, b)
}

func (s *E2EEService) PutPrekeys(ctx context.Context, deviceID string, keys map[int]string) error {
	if len(keys) == 0 || len(keys) > 100 {
		return ErrValidation
	}
	return s.keys.AddPrekeys(ctx, deviceID, keys)
}

func (s *E2EEService) GetUserBundle(ctx context.Context, userID string) (domain.DeviceKeyBundle, error) {
	b, err := s.keys.BundleForUser(ctx, userID)
	if err == repository.ErrNotFound {
		return domain.DeviceKeyBundle{}, ErrNotFound
	}
	return b, err
}

type StatusCallService struct {
	repo *repository.StatusCallRepo
	chat *ChatService
	hub  *realtime.Hub
}

func NewStatusCallService(repo *repository.StatusCallRepo, chat *ChatService, hub *realtime.Hub) *StatusCallService {
	return &StatusCallService{repo: repo, chat: chat, hub: hub}
}

func (s *StatusCallService) PostStatus(ctx context.Context, userID, body string, mediaID *string) (domain.StatusPost, error) {
	p := domain.StatusPost{
		ID: uuid.NewString(), UserID: userID, Body: strings.TrimSpace(body), MediaID: mediaID,
		CreatedAt: time.Now().UTC(), ExpiresAt: time.Now().UTC().Add(24 * time.Hour),
	}
	if p.Body == "" && mediaID == nil {
		return domain.StatusPost{}, ErrValidation
	}
	if err := s.repo.CreateStatus(ctx, p); err != nil {
		return domain.StatusPost{}, err
	}
	return p, nil
}

func (s *StatusCallService) Feed(ctx context.Context, userID string) ([]domain.StatusPost, error) {
	return s.repo.ListActive(ctx, userID)
}

func (s *StatusCallService) View(ctx context.Context, userID, statusID string) error {
	return s.repo.ViewStatus(ctx, statusID, userID)
}

func (s *StatusCallService) StartCall(ctx context.Context, callerID, conversationID, kind, sdpOffer string) (domain.CallSession, error) {
	if kind != "voice" && kind != "video" {
		return domain.CallSession{}, ErrValidation
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, callerID)
	if err != nil || !ok {
		return domain.CallSession{}, ErrForbidden
	}
	members, err := s.chat.chat.MemberIDs(ctx, conversationID)
	if err != nil {
		return domain.CallSession{}, err
	}
	var callee string
	for _, m := range members {
		if m != callerID {
			callee = m
			break
		}
	}
	if callee == "" {
		return domain.CallSession{}, ErrValidation
	}
	offer := sdpOffer
	c := domain.CallSession{
		ID: uuid.NewString(), ConversationID: conversationID, CallerID: callerID, CalleeID: callee,
		Kind: kind, Status: "ringing", SDPOffer: &offer, CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateCall(ctx, c); err != nil {
		return domain.CallSession{}, err
	}
	raw, _ := json.Marshal(c)
	_ = s.hub.SendToUsers([]string{callee}, realtime.Envelope{Type: "call.invite", Payload: raw})
	return c, nil
}

func (s *StatusCallService) AnswerCall(ctx context.Context, userID, callID, status, sdpAnswer string) (domain.CallSession, error) {
	cur, err := s.repo.ByCallID(ctx, callID)
	if err != nil {
		return domain.CallSession{}, ErrNotFound
	}
	if userID != cur.CalleeID && userID != cur.CallerID {
		return domain.CallSession{}, ErrForbidden
	}
	var ans *string
	if sdpAnswer != "" {
		ans = &sdpAnswer
	}
	c, err := s.repo.UpdateCall(ctx, callID, status, ans)
	if err != nil {
		return domain.CallSession{}, err
	}
	raw, _ := json.Marshal(c)
	_ = s.hub.SendToUsers([]string{cur.CallerID, cur.CalleeID}, realtime.Envelope{Type: "call.update", Payload: raw})
	return c, nil
}

func (s *StatusCallService) SetDisappearing(ctx context.Context, userID, conversationID string, seconds int) error {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	if seconds < 0 {
		return ErrValidation
	}
	return s.repo.SetDisappearing(ctx, conversationID, seconds)
}
