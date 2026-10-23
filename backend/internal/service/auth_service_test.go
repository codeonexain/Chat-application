package service_test

import (
	"context"
	"os"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/joho/godotenv"
	"github.com/relay/chat/internal/platform/migrate"
	"github.com/relay/chat/internal/platform/postgres"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func testAuth(t *testing.T) (*service.AuthService, *service.AccountService, context.Context) {
	t.Helper()
	_ = godotenv.Load()
	_ = godotenv.Load("../.env")
	_ = godotenv.Load("../../.env")
	dsn := os.Getenv("POSTGRES_DSN")
	if dsn == "" {
		dsn = os.Getenv("TEST_POSTGRES_DSN")
	}
	if dsn == "" {
		t.Skip("POSTGRES_DSN not set")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	t.Cleanup(cancel)

	pool, err := postgres.Connect(ctx, dsn)
	if err != nil {
		t.Fatalf("postgres: %v", err)
	}
	t.Cleanup(pool.Close)

	// migrations from backend/migrations
	migDir := findMigrations(t)
	if err := migrate.Up(ctx, pool, migDir); err != nil {
		t.Fatalf("migrate: %v", err)
	}

	users := repository.NewUserRepo(pool)
	devices := repository.NewDeviceRepo(pool)
	refresh := repository.NewRefreshRepo(pool)
	profiles := repository.NewProfileRepo(pool)
	privacy := repository.NewPrivacyRepo(pool)
	blocks := repository.NewBlockRepo(pool)
	erasure := repository.NewErasureRepo(pool)

	auth := service.NewAuthService(users, devices, refresh, profiles, privacy, erasure, service.AuthConfig{
		JWTSecret:     "test-secret-at-least-32-characters-long",
		AccessTTL:     15 * time.Minute,
		RefreshTTL:    24 * time.Hour,
		DeletionGrace: 72 * time.Hour,
	})
	acct := service.NewAccountService(users, profiles, privacy, devices, blocks)
	return auth, acct, ctx
}

func findMigrations(t *testing.T) string {
	t.Helper()
	candidates := []string{"migrations", "../migrations", "../../migrations"}
	for _, c := range candidates {
		if st, err := os.Stat(c); err == nil && st.IsDir() {
			return c
		}
	}
	t.Fatal("migrations dir not found")
	return ""
}

func TestSignUpSignInRefreshReuse(t *testing.T) {
	auth, _, ctx := testAuth(t)
	email := "p1_" + uuid.NewString() + "@example.com"
	pass := "password123"

	sess, err := auth.SignUp(ctx, "Phase One", email, pass, service.DeviceInput{
		Platform: "test", DeviceName: "unit",
	})
	if err != nil {
		t.Fatalf("signup: %v", err)
	}
	if sess.Tokens.AccessToken == "" || sess.Tokens.RefreshToken == "" {
		t.Fatal("missing tokens")
	}

	_, err = auth.SignUp(ctx, "Dup", email, pass, service.DeviceInput{})
	if err != service.ErrEmailTaken {
		t.Fatalf("expected email taken, got %v", err)
	}

	login, err := auth.SignIn(ctx, email, pass, service.DeviceInput{Platform: "android"})
	if err != nil {
		t.Fatalf("signin: %v", err)
	}

	rotated, err := auth.Refresh(ctx, login.Tokens.RefreshToken)
	if err != nil {
		t.Fatalf("refresh: %v", err)
	}

	// Reuse old refresh → family revoked
	_, err = auth.Refresh(ctx, login.Tokens.RefreshToken)
	if err != service.ErrUnauthorized {
		t.Fatalf("expected reuse detection, got %v", err)
	}

	// Rotated token should also be dead after family revoke
	_, err = auth.Refresh(ctx, rotated.Tokens.RefreshToken)
	if err != service.ErrUnauthorized {
		t.Fatalf("expected family revoke, got %v", err)
	}
}

func TestInvalidCredentials(t *testing.T) {
	auth, _, ctx := testAuth(t)
	_, err := auth.SignIn(ctx, "nobody_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{})
	if err != service.ErrInvalidCredentials {
		t.Fatalf("got %v", err)
	}
}

func TestProfilePrivacyBlocks(t *testing.T) {
	auth, acct, ctx := testAuth(t)
	aEmail := "a_" + uuid.NewString() + "@example.com"
	bEmail := "b_" + uuid.NewString() + "@example.com"
	a, err := auth.SignUp(ctx, "Alice", aEmail, "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	b, err := auth.SignUp(ctx, "Bob", bEmail, "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}

	p, err := acct.UpdateProfile(ctx, a.User.ID, "Alice R", "hello", nil)
	if err != nil || p.DisplayName != "Alice R" {
		t.Fatalf("profile %#v err=%v", p, err)
	}
	priv, err := acct.GetPrivacy(ctx, a.User.ID)
	if err != nil {
		t.Fatal(err)
	}
	priv.ReadReceiptsEnabled = false
	priv.LastSeenVisibility = "nobody"
	priv, err = acct.UpdatePrivacy(ctx, priv)
	if err != nil || priv.ReadReceiptsEnabled {
		t.Fatalf("privacy %#v err=%v", priv, err)
	}

	if err := acct.Block(ctx, a.User.ID, b.User.ID); err != nil {
		t.Fatal(err)
	}
	blocks, err := acct.ListBlocks(ctx, a.User.ID)
	if err != nil || len(blocks) != 1 {
		t.Fatalf("blocks %#v err=%v", blocks, err)
	}
	if err := acct.Unblock(ctx, a.User.ID, b.User.ID); err != nil {
		t.Fatal(err)
	}
}

func TestLogoutAndDelete(t *testing.T) {
	auth, _, ctx := testAuth(t)
	email := "del_" + uuid.NewString() + "@example.com"
	sess, err := auth.SignUp(ctx, "Del", email, "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	if err := auth.Logout(ctx, sess.User.ID, sess.Device.ID); err != nil {
		t.Fatal(err)
	}
	sess2, err := auth.SignIn(ctx, email, "password123", service.DeviceInput{})
	if err != nil {
		t.Fatal(err)
	}
	if err := auth.DeleteAccount(ctx, sess2.User.ID); err != nil {
		t.Fatal(err)
	}
	_, err = auth.SignIn(ctx, email, "password123", service.DeviceInput{})
	if err != service.ErrAccountDisabled {
		t.Fatalf("expected disabled got %v", err)
	}
}
