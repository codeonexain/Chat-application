package push

import (
	"time"

	"github.com/relay/chat/internal/domain"
)

// InQuietHours reports whether now falls in the user's quiet window.
// Start/End are minutes from local midnight. Window may wrap past midnight.
func InQuietHours(p domain.PrivacySettings, timezone string, now time.Time) bool {
	if !p.QuietHoursEnabled {
		return false
	}
	loc := time.UTC
	if timezone != "" {
		if l, err := time.LoadLocation(timezone); err == nil {
			loc = l
		}
	}
	local := now.In(loc)
	mins := local.Hour()*60 + local.Minute()
	start := p.QuietHoursStart
	end := p.QuietHoursEnd
	if start == end {
		return true // full-day quiet
	}
	if start < end {
		return mins >= start && mins < end
	}
	// wraps midnight: e.g. 22:00–08:00
	return mins >= start || mins < end
}
