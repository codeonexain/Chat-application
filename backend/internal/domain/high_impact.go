package domain

import "time"

type ChatList struct {
	ID        string    `json:"id"`
	UserID    string    `json:"user_id"`
	Name      string    `json:"name"`
	CreatedAt time.Time `json:"created_at"`
	Members   []string  `json:"conversation_ids,omitempty"`
	Count     int       `json:"count,omitempty"`
}

type ScheduledMessage struct {
	ID             string     `json:"id"`
	UserID         string     `json:"user_id"`
	ConversationID string     `json:"conversation_id"`
	Body           string     `json:"body"`
	MessageType    string     `json:"message_type"`
	RunAt          time.Time  `json:"run_at"`
	Status         string     `json:"status"`
	CreatedAt      time.Time  `json:"created_at"`
	SentMessageID  *string    `json:"sent_message_id,omitempty"`
}

type ScheduledCall struct {
	ID             string    `json:"id"`
	UserID         string    `json:"user_id"`
	ConversationID string    `json:"conversation_id"`
	Kind           string    `json:"kind"`
	RunAt          time.Time `json:"run_at"`
	Status         string    `json:"status"`
	CreatedAt      time.Time `json:"created_at"`
}

type CommunityEvent struct {
	ID          string     `json:"id"`
	CommunityID string     `json:"community_id"`
	CreatorID   string     `json:"creator_id"`
	Title       string     `json:"title"`
	Description string     `json:"description"`
	StartsAt    time.Time  `json:"starts_at"`
	EndsAt      *time.Time `json:"ends_at,omitempty"`
	CreatedAt   time.Time  `json:"created_at"`
	MyRSVP      string     `json:"my_rsvp,omitempty"`
	Going       int        `json:"going_count,omitempty"`
	Maybe       int        `json:"maybe_count,omitempty"`
}

type CommunityAnnouncement struct {
	ID          string    `json:"id"`
	CommunityID string    `json:"community_id"`
	AuthorID    string    `json:"author_id"`
	Body        string    `json:"body"`
	CreatedAt   time.Time `json:"created_at"`
}

type VoiceRoom struct {
	ID             string    `json:"id"`
	ConversationID string    `json:"conversation_id"`
	CreatedBy      string    `json:"created_by"`
	Title          string    `json:"title"`
	Status         string    `json:"status"`
	CreatedAt      time.Time `json:"created_at"`
	Participants   []string  `json:"participant_ids,omitempty"`
}

type CallLinkResult struct {
	CallID    string `json:"call_id"`
	LinkToken string `json:"link_token"`
	LinkURL   string `json:"link_url"`
	Kind      string `json:"kind"`
}
