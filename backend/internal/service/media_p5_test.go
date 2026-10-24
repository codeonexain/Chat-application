package service_test

import (
	"bytes"
	"strings"
	"testing"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/platform/objectstore"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func TestMediaAllowlistAndSHA(t *testing.T) {
	s := newStack(t)
	store := objectstore.NewMemory()
	mediaRepo := repository.NewMediaRepo(s.pool)
	mediaSvc := service.NewMediaService(mediaRepo, s.chat, store, "http://localhost", nil)

	u, err := s.auth.SignUp(s.ctx, "Media", "med_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}

	_, err = mediaSvc.CreateUpload(s.ctx, u.User.ID, "application/x-msdownload")
	if err != service.ErrValidation {
		t.Fatalf("want validation for bad mime got %v", err)
	}

	m, err := mediaSvc.CreateUpload(s.ctx, u.User.ID, "application/octet-stream")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(m.UploadURL, "/v1/media/") {
		t.Fatalf("memory fallback upload url: %s", m.UploadURL)
	}
	png := []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n', 0, 1, 2, 3}
	_, err = mediaSvc.Upload(s.ctx, u.User.ID, m.ID, bytes.NewReader(png), int64(len(png)))
	if err != nil {
		t.Fatal(err)
	}
	got, err := mediaSvc.Complete(s.ctx, u.User.ID, m.ID, int64(len(png)))
	if err != nil {
		t.Fatal(err)
	}
	if got.SHA256 == "" {
		t.Fatal("expected sha256")
	}
	if got.ByteSize != int64(len(png)) {
		t.Fatalf("size %d", got.ByteSize)
	}
}

func TestLinkPreviewBlocksPrivate(t *testing.T) {
	s := newStack(t)
	lp := service.NewLinkPreviewService(repository.NewLinkPreviewRepo(s.pool))
	_, err := lp.Fetch(s.ctx, "http://127.0.0.1/")
	if err != service.ErrValidation {
		t.Fatalf("127.0.0.1 want validation got %v", err)
	}
	_, err = lp.Fetch(s.ctx, "http://10.0.0.1/secret")
	if err != service.ErrValidation {
		t.Fatalf("10.0.0.1 want validation got %v", err)
	}
	_, err = lp.Fetch(s.ctx, "http://localhost/x")
	if err != service.ErrValidation {
		t.Fatalf("localhost want validation got %v", err)
	}
}

func TestMediaQuotaExceeded(t *testing.T) {
	s := newStack(t)
	store := objectstore.NewMemory()
	mediaRepo := repository.NewMediaRepo(s.pool)
	mediaSvc := service.NewMediaService(mediaRepo, s.chat, store, "http://localhost", nil)

	u, err := s.auth.SignUp(s.ctx, "Quota", "q_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	_, err = s.pool.Exec(s.ctx, `UPDATE users SET media_bytes_used = $1 WHERE id = $2`, service.MaxUserMediaBytes, u.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	_, err = mediaSvc.CreateUpload(s.ctx, u.User.ID, "application/octet-stream")
	if err != service.ErrValidation {
		t.Fatalf("want quota validation got %v", err)
	}
}

func TestMediaVoiceSizeCap(t *testing.T) {
	s := newStack(t)
	store := objectstore.NewMemory()
	mediaRepo := repository.NewMediaRepo(s.pool)
	mediaSvc := service.NewMediaService(mediaRepo, s.chat, store, "http://localhost", nil)

	u, err := s.auth.SignUp(s.ctx, "Voice", "v_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	m, err := mediaSvc.CreateUpload(s.ctx, u.User.ID, "audio/mpeg")
	if err != nil {
		t.Fatal(err)
	}
	oversized := objectstore.MaxVoiceBytes + 1
	_, err = mediaSvc.Upload(s.ctx, u.User.ID, m.ID, bytes.NewReader(make([]byte, oversized)), int64(oversized))
	if err != service.ErrValidation {
		t.Fatalf("want voice size validation got %v", err)
	}
}

func TestMediaMagicMismatch(t *testing.T) {
	s := newStack(t)
	store := objectstore.NewMemory()
	mediaRepo := repository.NewMediaRepo(s.pool)
	mediaSvc := service.NewMediaService(mediaRepo, s.chat, store, "http://localhost", nil)

	u, err := s.auth.SignUp(s.ctx, "Magic", "mag_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	m, err := mediaSvc.CreateUpload(s.ctx, u.User.ID, "image/jpeg")
	if err != nil {
		t.Fatal(err)
	}
	// Put PNG bytes under a jpeg declaration via store, then Complete sniffs.
	png := []byte{0x89, 'P', 'N', 'G', '\r', '\n', 0x1a, '\n', 0, 1, 2, 3}
	if err := store.Put(s.ctx, m.StorageKey, "image/jpeg", bytes.NewReader(png), int64(len(png))); err != nil {
		t.Fatal(err)
	}
	_, err = mediaSvc.Complete(s.ctx, u.User.ID, m.ID, int64(len(png)))
	if err != service.ErrValidation {
		t.Fatalf("want magic mismatch validation got %v", err)
	}
}

func TestDFEOrphansMedia(t *testing.T) {
	s := newStack(t)
	store := objectstore.NewMemory()
	mediaRepo := repository.NewMediaRepo(s.pool)
	s.chat.WithMedia(mediaRepo)
	mediaSvc := service.NewMediaService(mediaRepo, s.chat, store, "http://localhost", nil)

	a, err := s.auth.SignUp(s.ctx, "Alice", "dfa_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	b, err := s.auth.SignUp(s.ctx, "Bob", "dfb_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	conv, err := s.chat.EnsureDirect(s.ctx, a.User.ID, b.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	m, err := mediaSvc.CreateUpload(s.ctx, a.User.ID, "application/octet-stream")
	if err != nil {
		t.Fatal(err)
	}
	payload := []byte("hello-media")
	if _, err := mediaSvc.Upload(s.ctx, a.User.ID, m.ID, bytes.NewReader(payload), int64(len(payload))); err != nil {
		t.Fatal(err)
	}
	mid := m.ID
	msg, err := s.chat.Send(s.ctx, service.SendInput{
		ConversationID: conv.ID, SenderID: a.User.ID, SenderDeviceID: a.Device.ID,
		ClientMessageID: uuid.NewString(), Body: "pic", MediaID: &mid, MessageType: "media",
	})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := s.chat.DeleteForEveryone(s.ctx, a.User.ID, msg.ID); err != nil {
		t.Fatal(err)
	}
	cur, err := mediaRepo.ByID(s.ctx, mid)
	if err != nil {
		t.Fatal(err)
	}
	if cur.Status != "orphaned" {
		t.Fatalf("want orphaned got %s", cur.Status)
	}
}
