package service

import (
	"context"
	"encoding/json"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

var handleRe = regexp.MustCompile(`^[a-z0-9_]{3,32}$`)

type ChannelService struct {
	repo *repository.ChannelRepo
	hub  *realtime.Hub
}

func NewChannelService(repo *repository.ChannelRepo, hub *realtime.Hub) *ChannelService {
	return &ChannelService{repo: repo, hub: hub}
}

func (s *ChannelService) Create(ctx context.Context, ownerID, name, handle, description string) (domain.Channel, error) {
	name = strings.TrimSpace(name)
	handle = strings.ToLower(strings.TrimSpace(handle))
	description = strings.TrimSpace(description)
	if utf8.RuneCountInString(name) < 2 || utf8.RuneCountInString(name) > 80 {
		return domain.Channel{}, ErrValidation
	}
	if !handleRe.MatchString(handle) {
		return domain.Channel{}, ErrValidation
	}
	if utf8.RuneCountInString(description) > 500 {
		return domain.Channel{}, ErrValidation
	}
	c := domain.Channel{
		ID: uuid.NewString(), OwnerID: ownerID, Name: name, Handle: handle,
		Description: description, CreatedAt: time.Now().UTC(),
		FollowerCount: 1, Following: true, IsOwner: true,
	}
	if err := s.repo.Create(ctx, c); err != nil {
		return domain.Channel{}, err
	}
	return c, nil
}

func (s *ChannelService) Discover(ctx context.Context, userID, q string) ([]domain.Channel, error) {
	list, err := s.repo.ListDiscover(ctx, strings.TrimSpace(q), 30)
	if err != nil {
		return nil, err
	}
	return s.annotate(ctx, userID, list)
}

func (s *ChannelService) Following(ctx context.Context, userID string) ([]domain.Channel, error) {
	list, err := s.repo.ListFollowing(ctx, userID)
	if err != nil {
		return nil, err
	}
	for i := range list {
		list[i].Following = true
		list[i].IsOwner = list[i].OwnerID == userID
	}
	return list, nil
}

func (s *ChannelService) Get(ctx context.Context, userID, id string) (domain.Channel, error) {
	c, err := s.repo.ByID(ctx, id)
	if err != nil {
		return domain.Channel{}, ErrNotFound
	}
	c.IsOwner = c.OwnerID == userID
	c.Following, _ = s.repo.IsFollowing(ctx, id, userID)
	return c, nil
}

func (s *ChannelService) Follow(ctx context.Context, userID, channelID string) error {
	if _, err := s.repo.ByID(ctx, channelID); err != nil {
		return ErrNotFound
	}
	return s.repo.Follow(ctx, channelID, userID)
}

func (s *ChannelService) Unfollow(ctx context.Context, userID, channelID string) error {
	return s.repo.Unfollow(ctx, channelID, userID)
}

func (s *ChannelService) Post(ctx context.Context, userID, channelID, body string, mediaID *string) (domain.ChannelPost, error) {
	c, err := s.repo.ByID(ctx, channelID)
	if err != nil {
		return domain.ChannelPost{}, ErrNotFound
	}
	if c.OwnerID != userID {
		return domain.ChannelPost{}, ErrForbidden
	}
	body = strings.TrimSpace(body)
	if (body == "" && mediaID == nil) || utf8.RuneCountInString(body) > 4000 {
		return domain.ChannelPost{}, ErrValidation
	}
	p := domain.ChannelPost{
		ID: uuid.NewString(), ChannelID: channelID, AuthorID: userID,
		Body: body, MediaID: mediaID, CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreatePost(ctx, p); err != nil {
		return domain.ChannelPost{}, err
	}
	if s.hub != nil {
		followers, _ := s.repo.FollowerIDs(ctx, channelID)
		raw, _ := json.Marshal(map[string]any{
			"channel_id": channelID, "post": p, "channel_name": c.Name,
		})
		_ = s.hub.SendToUsers(followers, realtime.Envelope{Type: "channel.post", Payload: raw})
	}
	return p, nil
}

func (s *ChannelService) ListPosts(ctx context.Context, channelID string) ([]domain.ChannelPost, error) {
	if _, err := s.repo.ByID(ctx, channelID); err != nil {
		return nil, ErrNotFound
	}
	return s.repo.ListPosts(ctx, channelID, 50)
}

func (s *ChannelService) annotate(ctx context.Context, userID string, list []domain.Channel) ([]domain.Channel, error) {
	for i := range list {
		list[i].IsOwner = list[i].OwnerID == userID
		list[i].Following, _ = s.repo.IsFollowing(ctx, list[i].ID, userID)
	}
	return list, nil
}
