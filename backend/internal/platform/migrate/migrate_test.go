package migrate_test

import (
	"context"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/relay/chat/internal/platform/migrate"
)

func TestMigrateUpIdempotent(t *testing.T) {
	dsn := os.Getenv("TEST_POSTGRES_DSN")
	if dsn == "" {
		t.Skip("TEST_POSTGRES_DSN not set")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()

	dir := t.TempDir()
	sql := `CREATE TABLE IF NOT EXISTS migrate_probe (id INT PRIMARY KEY);`
	if err := os.WriteFile(filepath.Join(dir, "001_probe.sql"), []byte(sql), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := migrate.Up(ctx, pool, dir); err != nil {
		t.Fatal(err)
	}
	if err := migrate.Up(ctx, pool, dir); err != nil {
		t.Fatalf("second apply: %v", err)
	}
}
