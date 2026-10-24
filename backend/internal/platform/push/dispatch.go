package push

import (
	"errors"
	"time"
)

// BackoffForAttempt returns delay before next retry (1-based attempt after failure).
func BackoffForAttempt(attempts int) time.Duration {
	switch {
	case attempts <= 1:
		return 30 * time.Second
	case attempts == 2:
		return 2 * time.Minute
	case attempts == 3:
		return 10 * time.Minute
	case attempts == 4:
		return 30 * time.Minute
	default:
		return time.Hour
	}
}

func IsInvalidToken(err error) bool {
	return errors.Is(err, ErrInvalidToken)
}
