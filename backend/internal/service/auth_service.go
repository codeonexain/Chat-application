package service

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/repository"
)

var (
	ErrInvalidCredentials = errors.New("invalid email or password")
	ErrEmailTaken         = errors.New("email already registered")
)

type AuthService struct {
	users  *repository.UserRepo
	secret string
}

func NewAuthService(users *repository.UserRepo, secret string) *AuthService {
	return &AuthService{users: users, secret: secret}
}

func (s *AuthService) SignUp(ctx context.Context, name, email, password string) (domain.User, error) {
	email = strings.TrimSpace(strings.ToLower(email))
	name = strings.TrimSpace(name)
	if len(name) < 2 || !strings.Contains(email, "@") || len(password) < 6 {
		return domain.User{}, ErrInvalidCredentials
	}

	if _, err := s.users.ByEmail(ctx, email); err == nil {
		return domain.User{}, ErrEmailTaken
	}

	user := domain.User{
		ID:           uuid.NewString(),
		Email:        email,
		DisplayName:  name,
		PasswordHash: hashPassword(password, s.secret),
		Bio:          "New on Relay",
		CreatedAt:    time.Now().UTC(),
	}
	if err := s.users.Create(ctx, user); err != nil {
		return domain.User{}, err
	}
	return user, nil
}

func (s *AuthService) SignIn(ctx context.Context, email, password string) (domain.User, error) {
	email = strings.TrimSpace(strings.ToLower(email))
	user, err := s.users.ByEmail(ctx, email)
	if err != nil {
		return domain.User{}, ErrInvalidCredentials
	}
	if user.PasswordHash != hashPassword(password, s.secret) {
		return domain.User{}, ErrInvalidCredentials
	}
	return user, nil
}

func hashPassword(password, secret string) string {
	sum := sha256.Sum256([]byte(secret + "::" + password))
	return hex.EncodeToString(sum[:])
}
