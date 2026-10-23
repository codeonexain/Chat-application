package config

import (
	"fmt"
	"os"

	"github.com/joho/godotenv"
)

type Config struct {
	AppEnv         string
	HTTPAddr       string
	PostgresDSN    string
	RedisAddr      string
	RedisPassword  string
	RedisDB        int
	NATSURL        string
	JWTSecret      string
	WSAllowOrigin  string
}

func Load() (Config, error) {
	_ = godotenv.Load()

	cfg := Config{
		AppEnv:        getenv("APP_ENV", "development"),
		HTTPAddr:      getenv("HTTP_ADDR", ":8080"),
		PostgresDSN:   getenv("POSTGRES_DSN", "postgres://relay:relay@localhost:5432/relay?sslmode=disable"),
		RedisAddr:     getenv("REDIS_ADDR", "localhost:6379"),
		RedisPassword: getenv("REDIS_PASSWORD", ""),
		RedisDB:       0,
		NATSURL:       getenv("NATS_URL", "nats://localhost:4222"),
		JWTSecret:     getenv("JWT_SECRET", "dev-secret"),
		WSAllowOrigin: getenv("WS_ALLOW_ORIGIN", "*"),
	}

	if cfg.PostgresDSN == "" {
		return Config{}, fmt.Errorf("POSTGRES_DSN is required")
	}
	return cfg, nil
}

func getenv(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}
