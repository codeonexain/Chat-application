package domain

import "time"

type MessageEditRevision struct {
	ID           string    `json:"id"`
	MessageID    string    `json:"message_id"`
	EditorID     string    `json:"editor_id"`
	PreviousBody string    `json:"previous_body"`
	EditedAt     time.Time `json:"edited_at"`
}

type MessageInfo struct {
	MessageID string              `json:"message_id"`
	CreatedAt time.Time           `json:"created_at"`
	EditedAt  *time.Time          `json:"edited_at,omitempty"`
	ViewOnce  bool                `json:"view_once"`
	Recipients []MessageRecipient `json:"recipients"`
	Edits     []MessageEditRevision `json:"edits,omitempty"`
}

type MessageRecipient struct {
	UserID    string    `json:"user_id"`
	Name      string    `json:"name,omitempty"`
	State     string    `json:"state"`
	UpdatedAt time.Time `json:"updated_at"`
}

type ConversationTheme struct {
	ConversationID string    `json:"conversation_id"`
	WallpaperKey   string    `json:"wallpaper_key"`
	WallpaperURL   string    `json:"wallpaper_url"`
	BubbleTint     string    `json:"bubble_tint"`
	BubbleMine     string    `json:"bubble_mine,omitempty"`
	BubbleTheirs   string    `json:"bubble_theirs,omitempty"`
	Accent         string    `json:"accent,omitempty"`
	Pattern        string    `json:"pattern,omitempty"`
	UpdatedAt      time.Time `json:"updated_at"`
}

type BroadcastList struct {
	ID        string    `json:"id"`
	UserID    string    `json:"user_id"`
	Name      string    `json:"name"`
	CreatedAt time.Time `json:"created_at"`
	Members   []string  `json:"member_ids,omitempty"`
	Count     int       `json:"count,omitempty"`
}

type ConversationEvent struct {
	ID             string     `json:"id"`
	ConversationID string     `json:"conversation_id"`
	CreatorID      string     `json:"creator_id"`
	Title          string     `json:"title"`
	Description    string     `json:"description"`
	StartsAt       time.Time  `json:"starts_at"`
	EndsAt         *time.Time `json:"ends_at,omitempty"`
	CreatedAt      time.Time  `json:"created_at"`
	MyRSVP         string     `json:"my_rsvp,omitempty"`
	PlusOnes       int        `json:"plus_ones,omitempty"`
	Going          int        `json:"going_count,omitempty"`
	Maybe          int        `json:"maybe_count,omitempty"`
}

type MissedCallNote struct {
	ID        string    `json:"id"`
	CallID    string    `json:"call_id"`
	SenderID  string    `json:"sender_id"`
	Kind      string    `json:"kind"`
	MediaID   *string   `json:"media_id,omitempty"`
	Body      string    `json:"body"`
	CreatedAt time.Time `json:"created_at"`
}

type UserSticker struct {
	ID        string    `json:"id"`
	UserID    string    `json:"user_id"`
	Emoji     string    `json:"emoji"`
	MediaID   *string   `json:"media_id,omitempty"`
	ImageURL  string    `json:"image_url"`
	CreatedAt time.Time `json:"created_at"`
}

type ConversationStorage struct {
	ConversationID string `json:"conversation_id"`
	MessageCount   int64  `json:"message_count"`
	MediaCount     int64  `json:"media_count"`
	ApproxBytes    int64  `json:"approx_bytes"`
}

type ChatExport struct {
	ID             string         `json:"id"`
	ConversationID string         `json:"conversation_id"`
	Status         string         `json:"status"`
	CreatedAt      time.Time      `json:"created_at"`
	Payload        map[string]any `json:"payload,omitempty"`
}

type LocationPayload struct {
	Lat       float64 `json:"lat"`
	Lng       float64 `json:"lng"`
	Label     string  `json:"label,omitempty"`
	LiveUntil *string `json:"live_until,omitempty"`
}

type ContactPayload struct {
	Name  string `json:"name"`
	Email string `json:"email,omitempty"`
	Phone string `json:"phone,omitempty"`
	UserID string `json:"user_id,omitempty"`
}

type AlbumPayload struct {
	MediaIDs []string `json:"media_ids"`
	Caption  string   `json:"caption,omitempty"`
}
