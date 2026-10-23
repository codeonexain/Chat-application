package config

import (
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"

	"github.com/joho/godotenv"
)

type Config struct {
	AppEnv   string
	HTTPAddr string
	LogLevel string

	PostgresDSN string

	RedisAddr     string
	RedisPassword string
	RedisDB       int
	RequireRedis  bool

	NATSURL      string
	RequireNATS  bool

	MinioEndpoint  string
	MinioAccessKey string
	MinioSecretKey string
	MinioBucket    string
	MinioUseSSL    bool
	RequireMinio   bool

	JWTSecret string

	CORSAllowOrigins []string
	WSAllowOrigin    string

	RequestBodyLimitBytes int64
	RateLimitRPS          float64
	RateLimitBurst        int

	ShutdownTimeout  time.Duration
	ReadinessTimeout time.Duration

	AccessTokenTTL     time.Duration
	RefreshTokenTTL    time.Duration
	AccountDeletionGrace time.Duration
}

func Load() (Config, error) {
	_ = godotenv.Load()

	cfg := Config{
		AppEnv:                 strings.ToLower(getenv("APP_ENV", "development")),
		HTTPAddr:               getenv("HTTP_ADDR", ":8080"),
		LogLevel:               strings.ToLower(getenv("LOG_LEVEL", "info")),
		PostgresDSN:            os.Getenv("POSTGRES_DSN"),
		RedisAddr:              getenv("REDIS_ADDR", "localhost:6379"),
		RedisPassword:          getenv("REDIS_PASSWORD", ""),
		RedisDB:                getenvInt("REDIS_DB", 0),
		RequireRedis:           getenvBool("REQUIRE_REDIS", true),
		NATSURL:                getenv("NATS_URL", "nats://localhost:4222"),
		RequireNATS:            getenvBool("REQUIRE_NATS", true),
		MinioEndpoint:          getenv("MINIO_ENDPOINT", "localhost:9000"),
		MinioAccessKey:         getenv("MINIO_ACCESS_KEY", "relay"),
		MinioSecretKey:         getenv("MINIO_SECRET_KEY", "relayrelay"),
		MinioBucket:            getenv("MINIO_BUCKET", "relay"),
		MinioUseSSL:            getenvBool("MINIO_USE_SSL", false),
		RequireMinio:           getenvBool("REQUIRE_MINIO", true),
		JWTSecret:              os.Getenv("JWT_SECRET"),
		CORSAllowOrigins:       splitCSV(getenv("CORS_ALLOW_ORIGINS", "http://localhost:3000,http://localhost:8080")),
		WSAllowOrigin:          getenv("WS_ALLOW_ORIGIN", "*"),
		RequestBodyLimitBytes:  int64(getenvInt("REQUEST_BODY_LIMIT_BYTES", 1<<20)),
		RateLimitRPS:           getenvFloat("RATE_LIMIT_RPS", 20),
		RateLimitBurst:         getenvInt("RATE_LIMIT_BURST", 40),
		ShutdownTimeout:        getenvDuration("SHUTDOWN_TIMEOUT", 10*time.Second),
		ReadinessTimeout:       getenvDuration("READINESS_TIMEOUT", 2*time.Second),
		AccessTokenTTL:         getenvDuration("ACCESS_TOKEN_TTL", 15*time.Minute),
		RefreshTokenTTL:        getenvDuration("REFRESH_TOKEN_TTL", 30*24*time.Hour),
		AccountDeletionGrace:   getenvDuration("ACCOUNT_DELETION_GRACE", 30*24*time.Hour),
	}

	if err := cfg.Validate(); err != nil {
		return Config{}, err
	}
	return cfg, nil
}

func (c Config) Validate() error {
	var missing []string
	if strings.TrimSpace(c.PostgresDSN) == "" {
		missing = append(missing, "POSTGRES_DSN")
	}
	if strings.TrimSpace(c.JWTSecret) == "" {
		missing = append(missing, "JWT_SECRET")
	}
	if len(missing) > 0 {
		return fmt.Errorf("missing required env: %s", strings.Join(missing, ", "))
	}

	switch c.AppEnv {
	case "development", "test", "staging", "production":
	default:
		return fmt.Errorf("APP_ENV must be development|test|staging|production")
	}
	switch c.LogLevel {
	case "debug", "info", "warn", "error":
	default:
		return fmt.Errorf("LOG_LEVEL must be debug|info|warn|error")
	}
	if c.RequestBodyLimitBytes < 1024 {
		return fmt.Errorf("REQUEST_BODY_LIMIT_BYTES must be >= 1024")
	}
	if c.RateLimitRPS <= 0 || c.RateLimitBurst <= 0 {
		return fmt.Errorf("rate limit values must be positive")
	}
	if c.AccessTokenTTL < time.Minute || c.RefreshTokenTTL < time.Hour {
		return fmt.Errorf("token TTLs too short")
	}
	if c.AppEnv == "production" && len(c.JWTSecret) < 32 {
		return fmt.Errorf("JWT_SECRET must be a strong secret in production (>= 32 chars)")
	}
	return nil
}

func getenv(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func getenvInt(key string, fallback int) int {
	v := os.Getenv(key)
	if v == "" {
		return fallback
	}
	n, err := strconv.Atoi(v)
	if err != nil {
		return fallback
	}
	return n
}

func getenvFloat(key string, fallback float64) float64 {
	v := os.Getenv(key)
	if v == "" {
		return fallback
	}
	n, err := strconv.ParseFloat(v, 64)
	if err != nil {
		return fallback
	}
	return n
}

func getenvBool(key string, fallback bool) bool {
	v := os.Getenv(key)
	if v == "" {
		return fallback
	}
	b, err := strconv.ParseBool(v)
	if err != nil {
		return fallback
	}
	return b
}

func getenvDuration(key string, fallback time.Duration) time.Duration {
	v := os.Getenv(key)
	if v == "" {
		return fallback
	}
	d, err := time.ParseDuration(v)
	if err != nil {
		return fallback
	}
	return d
}

func splitCSV(v string) []string {
	parts := strings.Split(v, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		p = strings.TrimSpace(p)
		if p != "" {
			out = append(out, p)
		}
	}
	return out
}
