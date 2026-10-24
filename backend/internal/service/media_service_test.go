package service_test

import (
	"bytes"
	"context"
	"log/slog"
	"testing"

	"github.com/relay/chat/internal/platform/objectstore"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func TestMediaUploadRejectsOversize(t *testing.T) {
	store := objectstore.NewMemory()
	// Without DB this only validates store size path via Memory Put.
	big := bytes.Repeat([]byte("a"), objectstore.MaxObjectBytes+1)
	err := store.Put(context.Background(), "k", "text/plain", bytes.NewReader(big), int64(len(big)))
	if err == nil {
		t.Fatal("expected oversize rejection")
	}
	_ = slog.Default()
	_ = repository.MediaRepo{}
	_ = service.ErrValidation
}
