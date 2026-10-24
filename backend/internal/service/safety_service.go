package service

import (
	"context"

	"github.com/relay/chat/internal/platform/objectstore"
	"github.com/relay/chat/internal/repository"
)

type SafetyService struct {
	reports *repository.ReportRepo
	chat    *repository.ChatRepo
	erasure *repository.ErasureRepo
	media   *repository.MediaRepo
	store   objectstore.Store
}

func NewSafetyService(
	reports *repository.ReportRepo,
	chat *repository.ChatRepo,
	erasure *repository.ErasureRepo,
	media *repository.MediaRepo,
	store objectstore.Store,
) *SafetyService {
	return &SafetyService{reports: reports, chat: chat, erasure: erasure, media: media, store: store}
}

func (s *SafetyService) Report(ctx context.Context, reporterID string, targetUser, targetMsg *string, reason, detail string) (repository.AbuseReport, error) {
	if reason == "" {
		return repository.AbuseReport{}, ErrValidation
	}
	return s.reports.Create(ctx, reporterID, targetUser, targetMsg, reason, detail)
}

func (s *SafetyService) Export(ctx context.Context, userID string) ([]byte, error) {
	return s.reports.ExportAccount(ctx, userID)
}

func (s *SafetyService) ProcessErasureJobs(ctx context.Context, limit int) (int, error) {
	jobs, err := s.erasure.DueJobs(ctx, limit)
	if err != nil {
		return 0, err
	}
	n := 0
	for _, j := range jobs {
		_ = s.erasure.Mark(ctx, j.ID, "running")
		if s.media != nil && s.store != nil {
			keys, _ := s.media.StorageKeysForUser(ctx, j.UserID)
			for _, k := range keys {
				_ = s.store.Delete(ctx, k)
			}
		}
		if err := s.erasure.DeleteUserCascade(ctx, j.UserID); err != nil {
			_ = s.erasure.Mark(ctx, j.ID, "cancelled")
			continue
		}
		// Job row may cascade-delete with the user; treat success as completed.
		_ = s.erasure.Mark(ctx, j.ID, "done")
		n++
	}
	return n, nil
}
