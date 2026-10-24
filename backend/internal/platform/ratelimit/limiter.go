package ratelimit

import (
	"sync"
	"time"
)

// Limiter is a simple per-key token bucket used as the Phase 0 framework.
// Phase 1+ can swap the store for Redis without changing call sites.
type Limiter struct {
	mu      sync.Mutex
	buckets map[string]*bucket
	rate    float64
	burst   int
	now     func() time.Time
}

type bucket struct {
	tokens float64
	last   time.Time
}

type Decision struct {
	Allowed   bool
	Remaining int
	Limit     int
	RetryAfter time.Duration
}

func New(rate float64, burst int) *Limiter {
	return &Limiter{
		buckets: make(map[string]*bucket),
		rate:    rate,
		burst:   burst,
		now:     time.Now,
	}
}

func (l *Limiter) Burst() int { return l.burst }

func (l *Limiter) Allow(key string) bool {
	return l.Take(key).Allowed
}

func (l *Limiter) Take(key string) Decision {
	l.mu.Lock()
	defer l.mu.Unlock()

	now := l.now()
	b, ok := l.buckets[key]
	if !ok {
		l.buckets[key] = &bucket{tokens: float64(l.burst - 1), last: now}
		return Decision{Allowed: true, Remaining: l.burst - 1, Limit: l.burst}
	}

	elapsed := now.Sub(b.last).Seconds()
	b.tokens += elapsed * l.rate
	if b.tokens > float64(l.burst) {
		b.tokens = float64(l.burst)
	}
	b.last = now
	if b.tokens < 1 {
		wait := time.Duration((1-b.tokens)/l.rate*1000) * time.Millisecond
		if wait < time.Second {
			wait = time.Second
		}
		return Decision{Allowed: false, Remaining: 0, Limit: l.burst, RetryAfter: wait}
	}
	b.tokens--
	return Decision{Allowed: true, Remaining: int(b.tokens), Limit: l.burst}
}
