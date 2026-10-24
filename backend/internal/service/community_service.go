package service

import (
	"context"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/repository"
)

type CommunityService struct {
	repo *repository.CommunityRepo
	chat *ChatService
}

func NewCommunityService(repo *repository.CommunityRepo, chat *ChatService) *CommunityService {
	return &CommunityService{repo: repo, chat: chat}
}

func (s *CommunityService) Create(ctx context.Context, ownerID, name, description string) (domain.Community, error) {
	name = strings.TrimSpace(name)
	if utf8.RuneCountInString(name) < 2 || utf8.RuneCountInString(name) > 80 {
		return domain.Community{}, ErrValidation
	}
	if utf8.RuneCountInString(description) > 500 {
		return domain.Community{}, ErrValidation
	}
	c := domain.Community{
		ID: uuid.NewString(), Name: name, Description: strings.TrimSpace(description),
		OwnerID: ownerID, CreatedAt: time.Now().UTC(), MyRole: "owner",
		MemberCount: 1, GroupCount: 0,
	}
	if err := s.repo.Create(ctx, c); err != nil {
		return domain.Community{}, err
	}
	return c, nil
}

func (s *CommunityService) List(ctx context.Context, userID string) ([]domain.Community, error) {
	return s.repo.ListForUser(ctx, userID)
}

func (s *CommunityService) Get(ctx context.Context, userID, id string) (domain.CommunityDetail, error) {
	role, err := s.repo.MemberRole(ctx, id, userID)
	if err != nil {
		return domain.CommunityDetail{}, ErrForbidden
	}
	c, err := s.repo.ByID(ctx, id)
	if err != nil {
		return domain.CommunityDetail{}, ErrNotFound
	}
	c.MyRole = role
	members, err := s.repo.ListMembers(ctx, id)
	if err != nil {
		return domain.CommunityDetail{}, err
	}
	groups, err := s.repo.ListGroups(ctx, id)
	if err != nil {
		return domain.CommunityDetail{}, err
	}
	c.MemberCount = len(members)
	c.GroupCount = len(groups)
	return domain.CommunityDetail{Community: c, Members: members, Groups: groups}, nil
}

func (s *CommunityService) Update(ctx context.Context, userID, id, name, description string) error {
	role, err := s.repo.MemberRole(ctx, id, userID)
	if err != nil || (role != "owner" && role != "admin") {
		return ErrForbidden
	}
	name = strings.TrimSpace(name)
	if utf8.RuneCountInString(name) < 2 || utf8.RuneCountInString(name) > 80 {
		return ErrValidation
	}
	if utf8.RuneCountInString(description) > 500 {
		return ErrValidation
	}
	return s.repo.Update(ctx, id, name, strings.TrimSpace(description))
}

func (s *CommunityService) AddMember(ctx context.Context, actorID, communityID, userID, role string) error {
	actorRole, err := s.repo.MemberRole(ctx, communityID, actorID)
	if err != nil || (actorRole != "owner" && actorRole != "admin") {
		return ErrForbidden
	}
	if role == "" {
		role = "member"
	}
	if role != "member" && role != "admin" {
		return ErrValidation
	}
	if role == "admin" && actorRole != "owner" {
		return ErrForbidden
	}
	return s.repo.AddMember(ctx, communityID, userID, role)
}

func (s *CommunityService) RemoveMember(ctx context.Context, actorID, communityID, userID string) error {
	actorRole, err := s.repo.MemberRole(ctx, communityID, actorID)
	if err != nil {
		return ErrForbidden
	}
	if actorID != userID && actorRole != "owner" && actorRole != "admin" {
		return ErrForbidden
	}
	return s.repo.RemoveMember(ctx, communityID, userID)
}

func (s *CommunityService) LinkGroup(ctx context.Context, actorID, communityID, conversationID string) error {
	role, err := s.repo.MemberRole(ctx, communityID, actorID)
	if err != nil || (role != "owner" && role != "admin") {
		return ErrForbidden
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, actorID)
	if err != nil || !ok {
		return ErrForbidden
	}
	ctype, err := s.chat.chat.ConversationType(ctx, conversationID)
	if err != nil {
		return err
	}
	if ctype != "group" {
		return ErrValidation
	}
	return s.repo.AddGroup(ctx, communityID, conversationID)
}

func (s *CommunityService) UnlinkGroup(ctx context.Context, actorID, communityID, conversationID string) error {
	role, err := s.repo.MemberRole(ctx, communityID, actorID)
	if err != nil || (role != "owner" && role != "admin") {
		return ErrForbidden
	}
	return s.repo.RemoveGroup(ctx, communityID, conversationID)
}
