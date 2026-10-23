package wsticket

import (
	"crypto/rand"
	"encoding/hex"
	"sync"
	"time"
)

type Store struct {
	mu      sync.Mutex
	tickets map[string]entry
	ttl     time.Duration
}

type entry struct {
	UserID   string
	DeviceID string
	Exp      time.Time
}

func New(ttl time.Duration) *Store {
	return &Store{tickets: make(map[string]entry), ttl: ttl}
}

func (s *Store) Issue(userID, deviceID string) (string, time.Time, error) {
	b := make([]byte, 24)
	if _, err := rand.Read(b); err != nil {
		return "", time.Time{}, err
	}
	id := hex.EncodeToString(b)
	exp := time.Now().UTC().Add(s.ttl)
	s.mu.Lock()
	s.tickets[id] = entry{UserID: userID, DeviceID: deviceID, Exp: exp}
	s.mu.Unlock()
	return id, exp, nil
}

func (s *Store) Consume(id string) (userID, deviceID string, ok bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	e, exists := s.tickets[id]
	if !exists {
		return "", "", false
	}
	delete(s.tickets, id)
	if time.Now().UTC().After(e.Exp) {
		return "", "", false
	}
	return e.UserID, e.DeviceID, true
}
