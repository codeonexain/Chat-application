package push

import (
	"testing"
	"time"

	"github.com/relay/chat/internal/domain"
)

func TestInQuietHoursWrap(t *testing.T) {
	p := domain.PrivacySettings{
		QuietHoursEnabled: true,
		QuietHoursStart:   22 * 60, // 22:00
		QuietHoursEnd:     8 * 60,  // 08:00
	}
	// 23:00 UTC
	night := time.Date(2026, 1, 1, 23, 0, 0, 0, time.UTC)
	if !InQuietHours(p, "UTC", night) {
		t.Fatal("23:00 should be quiet")
	}
	day := time.Date(2026, 1, 1, 12, 0, 0, 0, time.UTC)
	if InQuietHours(p, "UTC", day) {
		t.Fatal("12:00 should not be quiet")
	}
	p.QuietHoursEnabled = false
	if InQuietHours(p, "UTC", night) {
		t.Fatal("disabled quiet hours")
	}
}

func TestInQuietHoursSameDay(t *testing.T) {
	p := domain.PrivacySettings{
		QuietHoursEnabled: true,
		QuietHoursStart:   13 * 60,
		QuietHoursEnd:     14 * 60,
	}
	in := time.Date(2026, 1, 1, 13, 30, 0, 0, time.UTC)
	if !InQuietHours(p, "UTC", in) {
		t.Fatal("13:30 should be quiet")
	}
	out := time.Date(2026, 1, 1, 14, 0, 0, 0, time.UTC)
	if InQuietHours(p, "UTC", out) {
		t.Fatal("14:00 end exclusive")
	}
}
