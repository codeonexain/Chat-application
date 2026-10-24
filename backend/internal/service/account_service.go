package service

import (
	"context"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/repository"
)

type AccountService struct {
	users    *repository.UserRepo
	profiles *repository.ProfileRepo
	privacy  *repository.PrivacyRepo
	devices  *repository.DeviceRepo
	blocks   *repository.BlockRepo
}

func NewAccountService(
	users *repository.UserRepo,
	profiles *repository.ProfileRepo,
	privacy *repository.PrivacyRepo,
	devices *repository.DeviceRepo,
	blocks *repository.BlockRepo,
) *AccountService {
	return &AccountService{users: users, profiles: profiles, privacy: privacy, devices: devices, blocks: blocks}
}

func (s *AccountService) GetProfile(ctx context.Context, userID string) (domain.Profile, error) {
	return s.profiles.ByUser(ctx, userID)
}

func (s *AccountService) UpdateProfile(ctx context.Context, userID, displayName, about string, avatarURL *string) (domain.Profile, error) {
	displayName = strings.TrimSpace(displayName)
	about = strings.TrimSpace(about)
	if utf8.RuneCountInString(displayName) < 2 || utf8.RuneCountInString(displayName) > 80 {
		return domain.Profile{}, ErrValidation
	}
	if utf8.RuneCountInString(about) > 280 {
		return domain.Profile{}, ErrValidation
	}
	if avatarURL != nil && len(*avatarURL) > 2048 {
		return domain.Profile{}, ErrValidation
	}
	p := domain.Profile{
		UserID: userID, DisplayName: displayName, About: about, AvatarURL: avatarURL, UpdatedAt: time.Now().UTC(),
	}
	if err := s.profiles.Upsert(ctx, p); err != nil {
		return domain.Profile{}, err
	}
	_ = s.users.UpdateDisplayName(ctx, userID, displayName)
	return p, nil
}

func (s *AccountService) GetPrivacy(ctx context.Context, userID string) (domain.PrivacySettings, error) {
	_ = s.privacy.EnsureDefault(ctx, userID)
	return s.privacy.ByUser(ctx, userID)
}

func (s *AccountService) UpdatePrivacy(ctx context.Context, p domain.PrivacySettings) (domain.PrivacySettings, error) {
	if !oneOf(p.LastSeenVisibility, "everyone", "contacts", "nobody") ||
		!oneOf(p.ProfilePhotoVisibility, "everyone", "contacts", "nobody") ||
		!oneOf(p.AddPermission, "everyone", "contacts") {
		return domain.PrivacySettings{}, ErrValidation
	}
	if p.QuietHoursStart < 0 || p.QuietHoursStart >= 1440 || p.QuietHoursEnd < 0 || p.QuietHoursEnd >= 1440 {
		return domain.PrivacySettings{}, ErrValidation
	}
	if err := s.privacy.Update(ctx, p); err != nil {
		return domain.PrivacySettings{}, err
	}
	return s.privacy.ByUser(ctx, p.UserID)
}

func (s *AccountService) ListDevices(ctx context.Context, userID string) ([]domain.Device, error) {
	return s.devices.ListActive(ctx, userID)
}

func (s *AccountService) RevokeDevice(ctx context.Context, userID, deviceID string) error {
	if err := s.devices.Revoke(ctx, deviceID, userID); err != nil {
		if errorsIsNotFound(err) {
			return ErrNotFound
		}
		return err
	}
	return nil
}

func (s *AccountService) Block(ctx context.Context, blockerID, blockedID string) error {
	if blockerID == blockedID {
		return ErrValidation
	}
	if _, err := s.users.ByID(ctx, blockedID); err != nil {
		return ErrNotFound
	}
	return s.blocks.Add(ctx, blockerID, blockedID)
}

func (s *AccountService) Unblock(ctx context.Context, blockerID, blockedID string) error {
	if err := s.blocks.Remove(ctx, blockerID, blockedID); err != nil {
		if errorsIsNotFound(err) {
			return ErrNotFound
		}
		return err
	}
	return nil
}

func (s *AccountService) ListBlocks(ctx context.Context, blockerID string) ([]domain.Block, error) {
	return s.blocks.List(ctx, blockerID)
}

func oneOf(v string, allowed ...string) bool {
	for _, a := range allowed {
		if v == a {
			return true
		}
	}
	return false
}

func errorsIsNotFound(err error) bool {
	return err == repository.ErrNotFound
}
