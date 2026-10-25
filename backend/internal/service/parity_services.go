package service

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"path"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/platform/objectstore"
	"github.com/relay/chat/internal/platform/queue"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

type MediaService struct {
	media  *repository.MediaRepo
	chat   *ChatService
	store  objectstore.Store
	base   string // public media base URL prefix
	logger *slog.Logger
}

func NewMediaService(media *repository.MediaRepo, chat *ChatService, store objectstore.Store, publicBase string, logger *slog.Logger) *MediaService {
	return &MediaService{media: media, chat: chat, store: store, base: strings.TrimRight(publicBase, "/"), logger: logger}
}

func (s *MediaService) CreateUpload(ctx context.Context, userID, contentType string) (domain.MediaObject, error) {
	if contentType == "" || !allowedMediaContentType(contentType) {
		return domain.MediaObject{}, ErrValidation
	}
	used, err := s.media.MediaBytesUsed(ctx, userID)
	if err != nil {
		return domain.MediaObject{}, err
	}
	if used >= MaxUserMediaBytes {
		return domain.MediaObject{}, ErrValidation
	}
	id := uuid.NewString()
	key := path.Join("media", userID, id)
	m := repository.NewPendingMedia(id, userID, contentType, key)
	if err := s.media.Create(ctx, m); err != nil {
		return domain.MediaObject{}, err
	}
	return s.decorate(ctx, m.ID)
}

func (s *MediaService) Upload(ctx context.Context, userID, mediaID string, r io.Reader, declaredSize int64) (domain.MediaObject, error) {
	m, err := s.media.ByID(ctx, mediaID)
	if err != nil {
		return domain.MediaObject{}, ErrNotFound
	}
	if m.OwnerUserID != userID {
		return domain.MediaObject{}, ErrForbidden
	}
	if m.Status != "pending" && m.Status != "uploaded" {
		return domain.MediaObject{}, ErrValidation
	}
	if s.store == nil {
		return domain.MediaObject{}, ErrUnavailable
	}
	max := maxBytesForContentType(m.ContentType)
	size := declaredSize
	if size < 0 {
		size = -1
	}
	if size > max {
		return domain.MediaObject{}, ErrValidation
	}
	limited := io.LimitReader(r, max+1)
	hasher := sha256.New()
	tee := io.TeeReader(limited, hasher)
	if err := s.store.Put(ctx, m.StorageKey, m.ContentType, tee, size); err != nil {
		return domain.MediaObject{}, err
	}
	headSize, _, err := s.store.Head(ctx, m.StorageKey)
	if err != nil {
		return domain.MediaObject{}, err
	}
	if headSize > max {
		_ = s.store.Delete(ctx, m.StorageKey)
		return domain.MediaObject{}, ErrValidation
	}
	if err := s.finishUpload(ctx, m, userID, headSize, hex.EncodeToString(hasher.Sum(nil))); err != nil {
		return domain.MediaObject{}, err
	}
	return s.decorate(ctx, mediaID)
}

func (s *MediaService) Complete(ctx context.Context, userID, mediaID string, byteSize int64) (domain.MediaObject, error) {
	m, err := s.media.ByID(ctx, mediaID)
	if err != nil {
		return domain.MediaObject{}, ErrNotFound
	}
	if m.OwnerUserID != userID {
		return domain.MediaObject{}, ErrForbidden
	}
	if s.store == nil {
		return domain.MediaObject{}, ErrUnavailable
	}
	size, _, err := s.store.Head(ctx, m.StorageKey)
	if err != nil {
		return domain.MediaObject{}, ErrValidation
	}
	if byteSize > 0 && size != byteSize {
		return domain.MediaObject{}, ErrValidation
	}
	max := maxBytesForContentType(m.ContentType)
	if size > max {
		_ = s.store.Delete(ctx, m.StorageKey)
		return domain.MediaObject{}, ErrValidation
	}
	sha, sniffed, err := s.hashAndSniff(ctx, m.StorageKey)
	if err != nil {
		return domain.MediaObject{}, ErrValidation
	}
	if sniffed != "" && !contentTypeCompatible(m.ContentType, sniffed) {
		_ = s.store.Delete(ctx, m.StorageKey)
		return domain.MediaObject{}, ErrValidation
	}
	if err := s.finishUpload(ctx, m, userID, size, sha); err != nil {
		return domain.MediaObject{}, err
	}
	return s.decorate(ctx, mediaID)
}

func (s *MediaService) finishUpload(ctx context.Context, m domain.MediaObject, userID string, size int64, sha string) error {
	used, err := s.media.MediaBytesUsed(ctx, userID)
	if err != nil {
		return err
	}
	prev := m.ByteSize
	delta := size - prev
	if m.Status == "pending" {
		delta = size
	}
	if used+delta > MaxUserMediaBytes {
		_ = s.store.Delete(ctx, m.StorageKey)
		return ErrValidation
	}
	// Dedupe: if same owner already has this hash, reuse storage key.
	if sha != "" {
		if existing, err := s.media.FindByOwnerSHA(ctx, userID, sha); err == nil && existing.ID != m.ID {
			_ = s.store.Delete(ctx, m.StorageKey)
			_ = s.media.ReuseStorageKey(ctx, m.ID, existing.StorageKey, size, sha)
			_ = s.media.MarkUploadedWithHash(ctx, m.ID, userID, size, sha)
			// Reused blob — do not double-count quota for shared storage.
			return nil
		}
	}
	if err := s.media.MarkUploadedWithHash(ctx, m.ID, userID, size, sha); err != nil {
		if err == repository.ErrNotFound {
			cur, err2 := s.media.ByID(ctx, m.ID)
			if err2 != nil {
				return ErrNotFound
			}
			if cur.Status == "uploaded" || cur.Status == "attached" {
				return nil
			}
			return ErrNotFound
		}
		return err
	}
	if delta != 0 {
		_ = s.media.AddMediaBytesUsed(ctx, userID, delta)
	}
	return nil
}

func (s *MediaService) hashAndSniff(ctx context.Context, key string) (sha string, sniffed string, err error) {
	rc, _, _, err := s.store.Get(ctx, key)
	if err != nil {
		return "", "", err
	}
	defer rc.Close()
	h := sha256.New()
	head := make([]byte, 512)
	n, _ := io.ReadFull(rc, head)
	head = head[:n]
	sniffed = sniffContentType(head)
	_, _ = h.Write(head)
	if _, err := io.Copy(h, rc); err != nil {
		return "", "", err
	}
	return hex.EncodeToString(h.Sum(nil)), sniffed, nil
}

func (s *MediaService) Get(ctx context.Context, userID, mediaID string) (domain.MediaObject, error) {
	ok, err := s.media.CanAccess(ctx, mediaID, userID)
	if err != nil || !ok {
		return domain.MediaObject{}, ErrForbidden
	}
	return s.decorate(ctx, mediaID)
}

func (s *MediaService) Open(ctx context.Context, userID, mediaID string) (io.ReadCloser, domain.MediaObject, error) {
	ok, err := s.media.CanAccess(ctx, mediaID, userID)
	if err != nil || !ok {
		return nil, domain.MediaObject{}, ErrForbidden
	}
	m, err := s.media.ByID(ctx, mediaID)
	if err != nil {
		return nil, domain.MediaObject{}, ErrNotFound
	}
	if s.store == nil {
		return nil, domain.MediaObject{}, ErrUnavailable
	}
	rc, ct, size, err := s.store.Get(ctx, m.StorageKey)
	if err != nil {
		return nil, domain.MediaObject{}, ErrNotFound
	}
	if ct != "" {
		m.ContentType = ct
	}
	m.ByteSize = size
	m.DownloadURL = s.downloadURL(ctx, m)
	return rc, m, nil
}

func (s *MediaService) OrphanIfUnreferenced(ctx context.Context, mediaID string) error {
	n, err := s.media.RefCount(ctx, mediaID)
	if err != nil {
		return err
	}
	if n > 0 {
		return nil
	}
	return s.media.MarkOrphaned(ctx, mediaID)
}

func (s *MediaService) GC(ctx context.Context) (int, error) {
	if s.store == nil {
		return 0, nil
	}
	cutoff := time.Now().UTC().Add(-7 * 24 * time.Hour)
	pending, err := s.media.ListPendingOlderThan(ctx, cutoff, 100)
	if err != nil {
		return 0, err
	}
	orphans, err := s.media.ListUnattachedUploaded(ctx, cutoff, 100)
	if err != nil {
		return 0, err
	}
	marked, err := s.media.ListOrphaned(ctx, 100)
	if err != nil {
		return 0, err
	}
	n := 0
	for _, m := range append(append(pending, orphans...), marked...) {
		_ = s.store.Delete(ctx, m.StorageKey)
		_ = s.media.MarkDeleted(ctx, m.ID)
		_ = s.media.AddMediaBytesUsed(ctx, m.OwnerUserID, -m.ByteSize)
		n++
	}
	return n, nil
}

func (s *MediaService) decorate(ctx context.Context, mediaID string) (domain.MediaObject, error) {
	m, err := s.media.ByID(ctx, mediaID)
	if err != nil {
		return domain.MediaObject{}, ErrNotFound
	}
	m.UploadURL = s.uploadURL(ctx, m)
	m.DownloadURL = s.downloadURL(ctx, m)
	return m, nil
}

func (s *MediaService) uploadURL(ctx context.Context, m domain.MediaObject) string {
	fallback := fmt.Sprintf("%s/v1/media/%s/upload", s.base, m.ID)
	if s.store == nil || m.Status != "pending" {
		return fallback
	}
	u, err := s.store.PresignPut(ctx, m.StorageKey, m.ContentType, objectstore.PresignTTL)
	if err != nil {
		if !errors.Is(err, objectstore.ErrNotSupported) && s.logger != nil {
			s.logger.Debug("presign put fallback", "err", err)
		}
		return fallback
	}
	return u
}

func (s *MediaService) downloadURL(ctx context.Context, m domain.MediaObject) string {
	fallback := fmt.Sprintf("%s/v1/media/%s/download", s.base, m.ID)
	if s.store == nil || (m.Status != "uploaded" && m.Status != "attached") {
		return fallback
	}
	u, err := s.store.PresignGet(ctx, m.StorageKey, objectstore.PresignTTL)
	if err != nil {
		return fallback
	}
	return u
}

// ValidateForSend ensures media is owned by sender and uploaded before attach.
func (s *MediaService) ValidateForSend(ctx context.Context, userID, mediaID string) error {
	m, err := s.media.ByID(ctx, mediaID)
	if err != nil {
		return ErrNotFound
	}
	if m.OwnerUserID != userID {
		return ErrForbidden
	}
	if m.Status != "uploaded" && m.Status != "attached" {
		return ErrValidation
	}
	if isAudioContentType(m.ContentType) && m.ByteSize > objectstore.MaxVoiceBytes {
		return ErrValidation
	}
	if m.ByteSize > objectstore.MaxObjectBytes {
		return ErrValidation
	}
	return nil
}

func (s *MediaService) MarkAttached(ctx context.Context, mediaID string) error {
	return s.media.MarkAttached(ctx, mediaID)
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
	keys    *repository.E2EERepo
	chat    *repository.ChatRepo
	backups *repository.BackupRepo
	store   objectstore.Store
	base    string
	hub     *realtime.Hub
}

func NewE2EEService(keys *repository.E2EERepo, hub *realtime.Hub) *E2EEService {
	return &E2EEService{keys: keys, hub: hub}
}

func (s *E2EEService) WithChat(chat *repository.ChatRepo) *E2EEService {
	s.chat = chat
	return s
}

func (s *E2EEService) WithBackups(backups *repository.BackupRepo, store objectstore.Store, publicBase string) *E2EEService {
	s.backups = backups
	s.store = store
	s.base = strings.TrimRight(publicBase, "/")
	return s
}

func (s *E2EEService) PutBundle(ctx context.Context, userID, deviceID string, b domain.DeviceKeyBundle) error {
	b.DeviceID = deviceID
	if b.IdentityKey == "" || b.SignedPrekey == "" || b.RegistrationID <= 0 {
		return ErrValidation
	}
	if err := s.keys.UpsertBundle(ctx, b); err != nil {
		return err
	}
	if s.hub != nil {
		raw, _ := json.Marshal(map[string]string{"user_id": userID, "device_id": deviceID})
		targets := []string{userID}
		if peers, err := s.keys.PeerUserIDsSharingChats(ctx, userID); err == nil {
			targets = append(targets, peers...)
		}
		_ = s.hub.SendToUsers(targets, realtime.Envelope{Type: "device.key_change", Payload: raw})
	}
	return nil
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
	if err != nil {
		return b, err
	}
	if s.hub != nil {
		if n, err := s.keys.UnusedPrekeyCount(ctx, b.DeviceID); err == nil && n < 10 {
			raw, _ := json.Marshal(map[string]any{"device_id": b.DeviceID, "remaining": n})
			_ = s.hub.SendToUsers([]string{userID}, realtime.Envelope{Type: "keys.prekeys.low", Payload: raw})
		}
	}
	return b, nil
}

func (s *E2EEService) ListUserBundles(ctx context.Context, userID string) ([]domain.DeviceKeyBundle, error) {
	return s.keys.BundlesForUser(ctx, userID)
}

func (s *E2EEService) BundlesForEncrypt(ctx context.Context, userID string) ([]domain.DeviceKeyBundle, error) {
	list, err := s.keys.BundlesForEncrypt(ctx, userID)
	if err != nil {
		return nil, err
	}
	if len(list) == 0 {
		return nil, ErrNotFound
	}
	if s.hub != nil {
		for _, b := range list {
			if n, err := s.keys.UnusedPrekeyCount(ctx, b.DeviceID); err == nil && n < 10 {
				raw, _ := json.Marshal(map[string]any{"device_id": b.DeviceID, "remaining": n})
				_ = s.hub.SendToUsers([]string{userID}, realtime.Envelope{Type: "keys.prekeys.low", Payload: raw})
			}
		}
	}
	return list, nil
}

func (s *E2EEService) AckSafetyNumber(ctx context.Context, userID, peerUserID, fingerprint string) error {
	if peerUserID == "" || fingerprint == "" {
		return ErrValidation
	}
	return s.keys.AckSafetyNumber(ctx, userID, peerUserID, fingerprint)
}

func (s *E2EEService) SetConversationE2EE(ctx context.Context, userID, conversationID string, required bool) error {
	if s.chat == nil {
		return ErrUnavailable
	}
	ok, err := s.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return ErrForbidden
	}
	return s.chat.SetE2EERequired(ctx, conversationID, required)
}

func (s *E2EEService) CreateBackup(ctx context.Context, userID, deviceID, contentType, label string) (repository.EncryptedBackup, error) {
	if s.backups == nil || s.store == nil {
		return repository.EncryptedBackup{}, ErrUnavailable
	}
	if contentType == "" {
		contentType = "application/octet-stream"
	}
	id := uuid.NewString()
	key := path.Join("backups", userID, id)
	dev := deviceID
	b := repository.NewPendingBackup(userID, &dev, key, contentType, label)
	b.ID = id
	if err := s.backups.Create(ctx, b); err != nil {
		return repository.EncryptedBackup{}, err
	}
	b.UploadURL = fmt.Sprintf("%s/v1/backups/%s/upload", s.base, id)
	b.DownloadURL = fmt.Sprintf("%s/v1/backups/%s/download", s.base, id)
	return b, nil
}

func (s *E2EEService) UploadBackup(ctx context.Context, userID, backupID string, r io.Reader, size int64) (repository.EncryptedBackup, error) {
	if s.backups == nil || s.store == nil {
		return repository.EncryptedBackup{}, ErrUnavailable
	}
	b, err := s.backups.ByID(ctx, backupID, userID)
	if err != nil {
		return repository.EncryptedBackup{}, ErrNotFound
	}
	if size < 0 {
		size = -1
	}
	if size > objectstore.MaxObjectBytes {
		return repository.EncryptedBackup{}, ErrValidation
	}
	limited := io.LimitReader(r, objectstore.MaxObjectBytes+1)
	if err := s.store.Put(ctx, b.StorageKey, b.ContentType, limited, size); err != nil {
		return repository.EncryptedBackup{}, err
	}
	head, _, err := s.store.Head(ctx, b.StorageKey)
	if err != nil {
		return repository.EncryptedBackup{}, err
	}
	_ = s.backups.UpdateSize(ctx, backupID, head)
	b.ByteSize = head
	b.DownloadURL = fmt.Sprintf("%s/v1/backups/%s/download", s.base, backupID)
	return b, nil
}

func (s *E2EEService) OpenBackup(ctx context.Context, userID, backupID string) (io.ReadCloser, repository.EncryptedBackup, error) {
	if s.backups == nil || s.store == nil {
		return nil, repository.EncryptedBackup{}, ErrUnavailable
	}
	b, err := s.backups.ByID(ctx, backupID, userID)
	if err != nil {
		return nil, repository.EncryptedBackup{}, ErrNotFound
	}
	rc, ct, size, err := s.store.Get(ctx, b.StorageKey)
	if err != nil {
		return nil, repository.EncryptedBackup{}, ErrNotFound
	}
	if ct != "" {
		b.ContentType = ct
	}
	b.ByteSize = size
	return rc, b, nil
}

func (s *E2EEService) ListBackups(ctx context.Context, userID string) ([]repository.EncryptedBackup, error) {
	if s.backups == nil {
		return nil, ErrUnavailable
	}
	list, err := s.backups.List(ctx, userID, 20)
	if err != nil {
		return nil, err
	}
	for i := range list {
		list[i].DownloadURL = fmt.Sprintf("%s/v1/backups/%s/download", s.base, list[i].ID)
	}
	return list, nil
}

func (s *E2EEService) LatestBackup(ctx context.Context, userID string) (repository.EncryptedBackup, error) {
	if s.backups == nil {
		return repository.EncryptedBackup{}, ErrUnavailable
	}
	b, err := s.backups.Latest(ctx, userID)
	if err != nil {
		return repository.EncryptedBackup{}, ErrNotFound
	}
	b.DownloadURL = fmt.Sprintf("%s/v1/backups/%s/download", s.base, b.ID)
	return b, nil
}

type ICEServer struct {
	URLs       []string `json:"urls"`
	Username   string   `json:"username,omitempty"`
	Credential string   `json:"credential,omitempty"`
}

type StatusCallService struct {
	repo       *repository.StatusCallRepo
	chat       *ChatService
	hub        *realtime.Hub
	bus        *queue.Bus
	iceServers []ICEServer
}

func NewStatusCallService(repo *repository.StatusCallRepo, chat *ChatService, hub *realtime.Hub, bus *queue.Bus, ice []ICEServer) *StatusCallService {
	return &StatusCallService{repo: repo, chat: chat, hub: hub, bus: bus, iceServers: ice}
}

func (s *StatusCallService) PostStatus(ctx context.Context, userID, body string, mediaID *string, musicTitle string, mentionedConv *string) (domain.StatusPost, error) {
	p := domain.StatusPost{
		ID: uuid.NewString(), UserID: userID, Body: strings.TrimSpace(body), MediaID: mediaID,
		MusicTitle: strings.TrimSpace(musicTitle), MentionedConversationID: mentionedConv,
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

func (s *StatusCallService) ListCalls(ctx context.Context, userID string) ([]domain.CallSession, error) {
	return s.repo.ListCallsForUser(ctx, userID, 50)
}

type CallStartResult struct {
	domain.CallSession
	ICEServers []ICEServer `json:"ice_servers"`
}

func (s *StatusCallService) StartCall(ctx context.Context, callerID, conversationID, kind, sdpOffer, calleeUserID string) (CallStartResult, error) {
	if kind != "voice" && kind != "video" {
		return CallStartResult{}, ErrValidation
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, callerID)
	if err != nil || !ok {
		return CallStartResult{}, ErrForbidden
	}
	members, err := s.chat.chat.MemberIDs(ctx, conversationID)
	if err != nil {
		return CallStartResult{}, err
	}
	callee := calleeUserID
	if callee == "" {
		for _, m := range members {
			if m != callerID {
				callee = m
				break
			}
		}
	}
	if callee == "" || callee == callerID {
		return CallStartResult{}, ErrValidation
	}
	memberOK := false
	for _, m := range members {
		if m == callee {
			memberOK = true
			break
		}
	}
	if !memberOK {
		return CallStartResult{}, ErrForbidden
	}
	offer := sdpOffer
	c := domain.CallSession{
		ID: uuid.NewString(), ConversationID: conversationID, CallerID: callerID, CalleeID: callee,
		Kind: kind, Status: "ringing", SDPOffer: &offer, CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateCall(ctx, c); err != nil {
		return CallStartResult{}, err
	}
	raw, _ := json.Marshal(c)
	_ = s.hub.SendToUsers([]string{callee}, realtime.Envelope{Type: "call.invite", Payload: raw})
	go s.ringTimeout(c.ID, callee, conversationID)
	return CallStartResult{CallSession: c, ICEServers: s.iceServers}, nil
}

func (s *StatusCallService) ringTimeout(callID, calleeID, conversationID string) {
	time.Sleep(45 * time.Second)
	cur, err := s.repo.ByCallID(context.Background(), callID)
	if err != nil || cur.Status != "ringing" {
		return
	}
	c, err := s.repo.UpdateCall(context.Background(), callID, "missed", nil)
	if err != nil {
		return
	}
	raw, _ := json.Marshal(c)
	_ = s.hub.SendToUsers([]string{cur.CallerID, cur.CalleeID}, realtime.Envelope{Type: "call.update", Payload: raw})
	if s.bus != nil {
		payload, _ := json.Marshal(map[string]string{
			"user_id": calleeID, "conversation_id": conversationID, "message_id": callID,
			"collapse_key": callID, "title": "Relay", "body": "Missed call",
		})
		_ = s.bus.Publish(queue.SubjectPushNotify, payload)
	}
}

func (s *StatusCallService) TrickleICE(ctx context.Context, userID, callID, candidate string) error {
	cur, err := s.repo.ByCallID(ctx, callID)
	if err != nil {
		return ErrNotFound
	}
	if userID != cur.CallerID && userID != cur.CalleeID {
		return ErrForbidden
	}
	peer := cur.CalleeID
	if userID == cur.CalleeID {
		peer = cur.CallerID
	}
	raw, _ := json.Marshal(map[string]string{
		"call_id": callID, "from_user_id": userID, "candidate": candidate,
	})
	_ = s.hub.SendToUsers([]string{peer}, realtime.Envelope{Type: "call.ice", Payload: raw})
	return nil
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
