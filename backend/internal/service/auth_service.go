package service

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"log/slog"
	"regexp"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/platform/mailer"
	"github.com/relay/chat/internal/platform/password"
	"github.com/relay/chat/internal/platform/token"
	"github.com/relay/chat/internal/repository"
)

var (
	ErrInvalidCredentials = errors.New("invalid email or password")
	ErrEmailTaken         = errors.New("email already registered")
	ErrValidation         = errors.New("validation failed")
	ErrUnauthorized       = errors.New("unauthorized")
	ErrForbidden          = errors.New("forbidden")
	ErrNotFound           = errors.New("not found")
	ErrAccountDisabled    = errors.New("account disabled")
	ErrUnavailable        = errors.New("service unavailable")
	ErrOTPInvalid         = errors.New("invalid or expired code")
)

var emailRe = regexp.MustCompile(`^[^@\s]+@[^@\s]+\.[^@\s]+$`)

type AuthConfig struct {
	JWTSecret            string
	AccessTTL            time.Duration
	RefreshTTL           time.Duration
	DeletionGrace        time.Duration
}

type TokenPair struct {
	AccessToken      string    `json:"access_token"`
	AccessExpiresAt  time.Time `json:"access_expires_at"`
	RefreshToken     string    `json:"refresh_token"`
	RefreshExpiresAt time.Time `json:"refresh_expires_at"`
	TokenType        string    `json:"token_type"`
}

type SessionResult struct {
	User   domain.User   `json:"user"`
	Device domain.Device `json:"device"`
	Tokens TokenPair     `json:"tokens"`
}

type DeviceInput struct {
	Platform   string
	DeviceName string
	AppVersion string
}

type AuthService struct {
	users    *repository.UserRepo
	devices  *repository.DeviceRepo
	refresh  *repository.RefreshRepo
	profiles *repository.ProfileRepo
	privacy  *repository.PrivacyRepo
	erasure  *repository.ErasureRepo
	resets   *repository.PasswordResetRepo
	links    *repository.DeviceLinkRepo
	otps     *repository.EmailOTPRepo
	mail     *mailer.Sender
	logger   *slog.Logger
	cfg      AuthConfig
}

func NewAuthService(
	users *repository.UserRepo,
	devices *repository.DeviceRepo,
	refresh *repository.RefreshRepo,
	profiles *repository.ProfileRepo,
	privacy *repository.PrivacyRepo,
	erasure *repository.ErasureRepo,
	cfg AuthConfig,
) *AuthService {
	return &AuthService{
		users: users, devices: devices, refresh: refresh,
		profiles: profiles, privacy: privacy, erasure: erasure, cfg: cfg,
	}
}

func (s *AuthService) WithPasswordResets(repo *repository.PasswordResetRepo, logger *slog.Logger) *AuthService {
	s.resets = repo
	s.logger = logger
	return s
}

func (s *AuthService) WithDeviceLinks(repo *repository.DeviceLinkRepo) *AuthService {
	s.links = repo
	return s
}

func (s *AuthService) WithEmailOTP(repo *repository.EmailOTPRepo, mail *mailer.Sender) *AuthService {
	s.otps = repo
	s.mail = mail
	return s
}

// RequestEmailOTP sends a 6-digit code. Always returns nil for signup/signin (anti-enumeration).
func (s *AuthService) RequestEmailOTP(ctx context.Context, email, purpose string) error {
	email = strings.TrimSpace(strings.ToLower(email))
	purpose = strings.TrimSpace(purpose)
	if !emailRe.MatchString(email) {
		return nil
	}
	if purpose != "signup" && purpose != "signin" && purpose != "verify" {
		return ErrValidation
	}
	if s.otps == nil {
		return ErrUnavailable
	}
	switch purpose {
	case "signup":
		if _, err := s.users.ByEmail(ctx, email); err == nil {
			return ErrEmailTaken
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return err
		}
	case "signin", "verify":
		user, err := s.users.ByEmail(ctx, email)
		if err != nil {
			return nil
		}
		if user.Status != domain.UserActive {
			return nil
		}
	}
	code, err := randomOTP6()
	if err != nil {
		return err
	}
	_ = s.otps.InvalidateOpen(ctx, email, purpose)
	now := time.Now().UTC()
	row := repository.EmailOTP{
		ID: uuid.NewString(), Email: email, Purpose: purpose,
		CodeHash: token.HashRefresh(code), ExpiresAt: now.Add(10 * time.Minute), CreatedAt: now,
	}
	if err := s.otps.Create(ctx, row); err != nil {
		return err
	}
	if s.mail != nil {
		_ = s.mail.SendOTP(email, purpose, code)
	} else if s.logger != nil {
		s.logger.Info("email otp issued (dev)", "email", email, "purpose", purpose, "code", code)
	}
	return nil
}

// CompleteOTPSignup verifies code then creates the account + session.
func (s *AuthService) CompleteOTPSignup(ctx context.Context, name, email, pass, code string, dev DeviceInput) (SessionResult, error) {
	email = strings.TrimSpace(strings.ToLower(email))
	name = strings.TrimSpace(name)
	if err := validateSignup(name, email, pass); err != nil {
		return SessionResult{}, err
	}
	if err := s.consumeOTP(ctx, email, "signup", code); err != nil {
		return SessionResult{}, err
	}
	if _, err := s.users.ByEmail(ctx, email); err == nil {
		return SessionResult{}, ErrEmailTaken
	} else if !errors.Is(err, pgx.ErrNoRows) {
		return SessionResult{}, err
	}
	hash, err := password.Hash(pass)
	if err != nil {
		return SessionResult{}, err
	}
	now := time.Now().UTC()
	verified := now
	user := domain.User{
		ID: uuid.NewString(), Email: email, DisplayName: name,
		PasswordHash: hash, Bio: "", Status: domain.UserActive,
		Locale: "en", Timezone: "UTC", CreatedAt: now, EmailVerifiedAt: &verified,
	}
	if err := s.users.Create(ctx, user); err != nil {
		return SessionResult{}, err
	}
	_ = s.users.MarkEmailVerified(ctx, user.ID)
	_ = s.profiles.Upsert(ctx, domain.Profile{
		UserID: user.ID, DisplayName: name, About: "", UpdatedAt: now,
	})
	_ = s.privacy.EnsureDefault(ctx, user.ID)
	return s.issueSession(ctx, user, dev)
}

// CompleteOTPSignIn verifies email OTP and issues a session (passwordless).
func (s *AuthService) CompleteOTPSignIn(ctx context.Context, email, code string, dev DeviceInput) (SessionResult, error) {
	email = strings.TrimSpace(strings.ToLower(email))
	if !emailRe.MatchString(email) {
		return SessionResult{}, ErrOTPInvalid
	}
	if err := s.consumeOTP(ctx, email, "signin", code); err != nil {
		return SessionResult{}, err
	}
	user, err := s.users.ByEmail(ctx, email)
	if err != nil || user.Status != domain.UserActive {
		return SessionResult{}, ErrOTPInvalid
	}
	_ = s.users.MarkEmailVerified(ctx, user.ID)
	user.EmailVerifiedAt = ptrTime(time.Now().UTC())
	return s.issueSession(ctx, user, dev)
}

// VerifyEmailOTP marks the authenticated user's email verified.
func (s *AuthService) VerifyEmailOTP(ctx context.Context, userID, email, code string) error {
	email = strings.TrimSpace(strings.ToLower(email))
	user, err := s.RequireActiveUser(ctx, userID)
	if err != nil {
		return err
	}
	if email == "" {
		email = user.Email
	}
	if !strings.EqualFold(email, user.Email) {
		return ErrForbidden
	}
	if err := s.consumeOTP(ctx, email, "verify", code); err != nil {
		return err
	}
	return s.users.MarkEmailVerified(ctx, userID)
}

func (s *AuthService) consumeOTP(ctx context.Context, email, purpose, code string) error {
	if s.otps == nil {
		return ErrUnavailable
	}
	code = strings.TrimSpace(code)
	if len(code) < 4 || len(code) > 8 {
		return ErrOTPInvalid
	}
	row, err := s.otps.LatestOpen(ctx, email, purpose)
	if err != nil {
		return ErrOTPInvalid
	}
	if time.Now().UTC().After(row.ExpiresAt) || row.Attempts >= 5 {
		_ = s.otps.Consume(ctx, row.ID)
		return ErrOTPInvalid
	}
	if row.CodeHash != token.HashRefresh(code) {
		_ = s.otps.BumpAttempts(ctx, row.ID)
		return ErrOTPInvalid
	}
	if err := s.otps.Consume(ctx, row.ID); err != nil {
		return ErrOTPInvalid
	}
	return nil
}

func randomOTP6() (string, error) {
	var b [3]byte
	if _, err := rand.Read(b[:]); err != nil {
		return "", err
	}
	n := int(b[0])<<16 | int(b[1])<<8 | int(b[2])
	return fmt.Sprintf("%06d", n%1000000), nil
}

func ptrTime(t time.Time) *time.Time { return &t }

func (s *AuthService) CreateDeviceLinkCode(ctx context.Context, userID, deviceID string) (domain.DeviceLinkCode, error) {
	if s.links == nil {
		return domain.DeviceLinkCode{}, ErrUnavailable
	}
	if _, err := s.RequireActiveUser(ctx, userID); err != nil {
		return domain.DeviceLinkCode{}, err
	}
	var raw [6]byte
	if _, err := rand.Read(raw[:]); err != nil {
		return domain.DeviceLinkCode{}, err
	}
	code := strings.ToUpper(hex.EncodeToString(raw[:]))
	expires := time.Now().UTC().Add(2 * time.Minute)
	var devicePtr *string
	if deviceID != "" {
		devicePtr = &deviceID
	}
	if err := s.links.Create(ctx, code, userID, devicePtr, expires); err != nil {
		return domain.DeviceLinkCode{}, err
	}
	return domain.DeviceLinkCode{
		Code: code, ExpiresAt: expires,
		QRPayload: "relay://link?code=" + code,
	}, nil
}

func (s *AuthService) RedeemDeviceLink(ctx context.Context, code string, dev DeviceInput) (SessionResult, error) {
	if s.links == nil {
		return SessionResult{}, ErrUnavailable
	}
	code = strings.ToUpper(strings.TrimSpace(code))
	if len(code) < 8 {
		return SessionResult{}, ErrValidation
	}
	userID, err := s.links.Consume(ctx, code)
	if err != nil {
		if errors.Is(err, repository.ErrConflict) || errors.Is(err, repository.ErrNotFound) {
			return SessionResult{}, ErrUnauthorized
		}
		return SessionResult{}, err
	}
	user, err := s.RequireActiveUser(ctx, userID)
	if err != nil {
		return SessionResult{}, err
	}
	return s.issueSession(ctx, user, dev)
}

func (s *AuthService) SignUp(ctx context.Context, name, email, pass string, dev DeviceInput) (SessionResult, error) {
	email = strings.TrimSpace(strings.ToLower(email))
	name = strings.TrimSpace(name)
	if err := validateSignup(name, email, pass); err != nil {
		return SessionResult{}, err
	}

	if _, err := s.users.ByEmail(ctx, email); err == nil {
		return SessionResult{}, ErrEmailTaken
	} else if !errors.Is(err, pgx.ErrNoRows) {
		return SessionResult{}, err
	}

	hash, err := password.Hash(pass)
	if err != nil {
		return SessionResult{}, err
	}

	now := time.Now().UTC()
	user := domain.User{
		ID: uuid.NewString(), Email: email, DisplayName: name,
		PasswordHash: hash, Bio: "", Status: domain.UserActive,
		Locale: "en", Timezone: "UTC", CreatedAt: now,
	}
	if err := s.users.Create(ctx, user); err != nil {
		return SessionResult{}, err
	}
	_ = s.profiles.Upsert(ctx, domain.Profile{
		UserID: user.ID, DisplayName: name, About: "", UpdatedAt: now,
	})
	_ = s.privacy.EnsureDefault(ctx, user.ID)

	return s.issueSession(ctx, user, dev)
}

func (s *AuthService) SignIn(ctx context.Context, email, pass string, dev DeviceInput) (SessionResult, error) {
	email = strings.TrimSpace(strings.ToLower(email))
	if email == "" || pass == "" {
		return SessionResult{}, ErrInvalidCredentials
	}
	user, err := s.users.ByEmail(ctx, email)
	if err != nil {
		// enumeration-resistant
		_, _ = password.Hash(pass)
		return SessionResult{}, ErrInvalidCredentials
	}
	ok, err := password.Verify(pass, user.PasswordHash)
	if err != nil || !ok {
		return SessionResult{}, ErrInvalidCredentials
	}
	if user.Status == domain.UserBanned || user.Status == domain.UserDeleted {
		return SessionResult{}, ErrAccountDisabled
	}
	if user.Status == domain.UserPendingDeletion {
		return SessionResult{}, ErrAccountDisabled
	}
	return s.issueSession(ctx, user, dev)
}

func (s *AuthService) Refresh(ctx context.Context, refreshPlain string) (SessionResult, error) {
	if refreshPlain == "" {
		return SessionResult{}, ErrUnauthorized
	}
	hash := token.HashRefresh(refreshPlain)
	existing, err := s.refresh.ByHash(ctx, hash)
	if err != nil {
		return SessionResult{}, ErrUnauthorized
	}

	// Reuse of a revoked/rotated token → revoke family.
	if existing.RevokedAt != nil {
		_ = s.refresh.RevokeFamily(ctx, existing.FamilyID)
		return SessionResult{}, ErrUnauthorized
	}
	if time.Now().UTC().After(existing.ExpiresAt) {
		return SessionResult{}, ErrUnauthorized
	}

	user, err := s.users.ByID(ctx, existing.UserID)
	if err != nil {
		return SessionResult{}, ErrUnauthorized
	}
	if user.Status != domain.UserActive {
		return SessionResult{}, ErrAccountDisabled
	}
	device, err := s.devices.ByID(ctx, existing.DeviceID)
	if err != nil || device.Status != "active" {
		return SessionResult{}, ErrUnauthorized
	}

	access, accessExp, err := token.IssueAccess(s.cfg.JWTSecret, user.ID, device.ID, s.cfg.AccessTTL)
	if err != nil {
		return SessionResult{}, err
	}
	plain, err := token.NewRefreshPlaintext()
	if err != nil {
		return SessionResult{}, err
	}
	newID := uuid.NewString()
	refreshExp := time.Now().UTC().Add(s.cfg.RefreshTTL)
	if err := s.refresh.Create(ctx, domain.RefreshToken{
		ID: newID, UserID: user.ID, DeviceID: device.ID, FamilyID: existing.FamilyID,
		TokenHash: token.HashRefresh(plain), ExpiresAt: refreshExp, CreatedAt: time.Now().UTC(),
	}); err != nil {
		return SessionResult{}, err
	}
	if err := s.refresh.MarkReplaced(ctx, existing.ID, newID); err != nil {
		return SessionResult{}, err
	}
	_ = s.devices.Touch(ctx, device.ID)

	user.PasswordHash = ""
	return SessionResult{
		User: user, Device: device,
		Tokens: TokenPair{
			AccessToken: access, AccessExpiresAt: accessExp,
			RefreshToken: plain, RefreshExpiresAt: refreshExp, TokenType: "Bearer",
		},
	}, nil
}

func (s *AuthService) Logout(ctx context.Context, userID, deviceID string) error {
	_ = s.refresh.RevokeDevice(ctx, deviceID)
	return s.devices.Revoke(ctx, deviceID, userID)
}

func (s *AuthService) LogoutAll(ctx context.Context, userID string) error {
	_ = s.refresh.RevokeUser(ctx, userID)
	return s.devices.RevokeAll(ctx, userID)
}

func (s *AuthService) DeleteAccount(ctx context.Context, userID, pass string) error {
	user, err := s.users.ByID(ctx, userID)
	if err != nil {
		return ErrUnauthorized
	}
	ok, err := password.Verify(pass, user.PasswordHash)
	if err != nil || !ok {
		return ErrInvalidCredentials
	}
	graceUntil := time.Now().UTC().Add(s.cfg.DeletionGrace)
	if err := s.users.ScheduleDeletion(ctx, userID, graceUntil); err != nil {
		return err
	}
	_ = s.erasure.Schedule(ctx, userID, graceUntil)
	_ = s.refresh.RevokeUser(ctx, userID)
	_ = s.devices.RevokeAll(ctx, userID)
	return nil
}

func (s *AuthService) ChangePassword(ctx context.Context, userID, currentPass, newPass string) error {
	if len(newPass) < 8 || len(newPass) > 128 {
		return ErrValidation
	}
	user, err := s.users.ByID(ctx, userID)
	if err != nil {
		return ErrUnauthorized
	}
	ok, err := password.Verify(currentPass, user.PasswordHash)
	if err != nil || !ok {
		return ErrInvalidCredentials
	}
	hash, err := password.Hash(newPass)
	if err != nil {
		return err
	}
	if err := s.users.UpdatePasswordHash(ctx, userID, hash); err != nil {
		return err
	}
	_ = s.refresh.RevokeUser(ctx, userID)
	if s.resets != nil {
		_ = s.resets.InvalidateUser(ctx, userID)
	}
	return nil
}

// ForgotPassword always returns nil (anti-enumeration). Logs reset URL when user exists.
func (s *AuthService) ForgotPassword(ctx context.Context, email string) error {
	email = strings.TrimSpace(strings.ToLower(email))
	if !emailRe.MatchString(email) {
		return nil
	}
	if s.resets == nil {
		return nil
	}
	user, err := s.users.ByEmail(ctx, email)
	if err != nil {
		return nil
	}
	if user.Status != domain.UserActive {
		return nil
	}
	plain, err := token.NewRefreshPlaintext()
	if err != nil {
		return nil
	}
	_ = s.resets.InvalidateUser(ctx, user.ID)
	expires := time.Now().UTC().Add(time.Hour)
	if _, err := s.resets.Create(ctx, user.ID, token.HashRefresh(plain), expires); err != nil {
		return nil
	}
	if s.logger != nil {
		s.logger.Info("password reset token issued (dev mailer)",
			"email", email,
			"reset_token", plain,
			"expires_at", expires,
		)
	}
	return nil
}

func (s *AuthService) ResetPassword(ctx context.Context, rawToken, newPass string) error {
	if s.resets == nil {
		return ErrUnavailable
	}
	if len(newPass) < 8 || len(newPass) > 128 || strings.TrimSpace(rawToken) == "" {
		return ErrValidation
	}
	row, err := s.resets.ByHash(ctx, token.HashRefresh(rawToken))
	if err != nil {
		return ErrUnauthorized
	}
	if row.UsedAt != nil || time.Now().UTC().After(row.ExpiresAt) {
		return ErrUnauthorized
	}
	hash, err := password.Hash(newPass)
	if err != nil {
		return err
	}
	if err := s.users.UpdatePasswordHash(ctx, row.UserID, hash); err != nil {
		return err
	}
	_ = s.resets.MarkUsed(ctx, row.ID)
	_ = s.resets.InvalidateUser(ctx, row.UserID)
	_ = s.refresh.RevokeUser(ctx, row.UserID)
	_ = s.devices.RevokeAll(ctx, row.UserID)
	return nil
}

func (s *AuthService) ParseAccess(raw string) (token.AccessClaims, error) {
	return token.ParseAccess(s.cfg.JWTSecret, raw)
}

func (s *AuthService) RequireActiveUser(ctx context.Context, userID string) (domain.User, error) {
	user, err := s.users.ByID(ctx, userID)
	if err != nil {
		return domain.User{}, ErrUnauthorized
	}
	if user.Status != domain.UserActive {
		return domain.User{}, ErrAccountDisabled
	}
	user.PasswordHash = ""
	return user, nil
}

func (s *AuthService) issueSession(ctx context.Context, user domain.User, dev DeviceInput) (SessionResult, error) {
	now := time.Now().UTC()
	device := domain.Device{
		ID: uuid.NewString(), UserID: user.ID,
		Platform: normalize(dev.Platform, "unknown"),
		DeviceName: normalize(dev.DeviceName, "Device"),
		AppVersion: strings.TrimSpace(dev.AppVersion),
		Status: "active", LastSeenAt: now, CreatedAt: now,
	}
	if utf8.RuneCountInString(device.DeviceName) > 64 {
		return SessionResult{}, ErrValidation
	}
	if err := s.devices.Create(ctx, device); err != nil {
		return SessionResult{}, err
	}

	access, accessExp, err := token.IssueAccess(s.cfg.JWTSecret, user.ID, device.ID, s.cfg.AccessTTL)
	if err != nil {
		return SessionResult{}, err
	}
	plain, err := token.NewRefreshPlaintext()
	if err != nil {
		return SessionResult{}, err
	}
	refreshExp := now.Add(s.cfg.RefreshTTL)
	familyID := uuid.NewString()
	if err := s.refresh.Create(ctx, domain.RefreshToken{
		ID: uuid.NewString(), UserID: user.ID, DeviceID: device.ID, FamilyID: familyID,
		TokenHash: token.HashRefresh(plain), ExpiresAt: refreshExp, CreatedAt: now,
	}); err != nil {
		return SessionResult{}, err
	}

	user.PasswordHash = ""
	return SessionResult{
		User: user, Device: device,
		Tokens: TokenPair{
			AccessToken: access, AccessExpiresAt: accessExp,
			RefreshToken: plain, RefreshExpiresAt: refreshExp, TokenType: "Bearer",
		},
	}, nil
}

func validateSignup(name, email, pass string) error {
	if utf8.RuneCountInString(name) < 2 || utf8.RuneCountInString(name) > 80 {
		return ErrValidation
	}
	if !emailRe.MatchString(email) || len(email) > 254 {
		return ErrValidation
	}
	if len(pass) < 8 || len(pass) > 128 {
		return ErrValidation
	}
	return nil
}

func normalize(v, fallback string) string {
	v = strings.TrimSpace(v)
	if v == "" {
		return fallback
	}
	return v
}
