package domain

import "time"

type ConversationType string

const (
	ConversationDirect ConversationType = "direct"
	ConversationGroup  ConversationType = "group"
)

type Conversation struct {
	ID        string           `json:"id"`
	Type      ConversationType `json:"type"`
	Title     string           `json:"title"`
	NextSeq   int64            `json:"-"`
	CreatedBy *string          `json:"created_by,omitempty"`
	CreatedAt time.Time        `json:"created_at"`
	UpdatedAt time.Time        `json:"updated_at"`
	// hydrated for list
	PeerUserID   string `json:"peer_user_id,omitempty"`
	PeerName     string `json:"peer_name,omitempty"`
	LastMessage  string `json:"last_message,omitempty"`
	LastSeq      int64  `json:"last_seq,omitempty"`
	UnreadCount  int64  `json:"unread_count,omitempty"`
}

type Message struct {
	ID                   string     `json:"id"`
	ConversationID       string     `json:"conversation_id"`
	SenderID             string     `json:"sender_id"`
	SenderDeviceID       *string    `json:"sender_device_id,omitempty"`
	ClientMessageID      *string    `json:"client_message_id,omitempty"`
	Seq                  int64      `json:"seq"`
	Body                 string     `json:"body"`
	ReplyToID            *string    `json:"reply_to_id,omitempty"`
	EditedAt             *time.Time `json:"edited_at,omitempty"`
	DeletedForEveryoneAt *time.Time `json:"deleted_for_everyone_at,omitempty"`
	CreatedAt            time.Time  `json:"created_at"`
	// DeliveryState is set for the sender when listing: sent|delivered|read.
	DeliveryState DeliveryState `json:"delivery_state,omitempty"`
}

type DeliveryState string

const (
	DeliverySent      DeliveryState = "sent"
	DeliveryDelivered DeliveryState = "delivered"
	DeliveryRead      DeliveryState = "read"
)

type MessageDelivery struct {
	MessageID       string        `json:"message_id"`
	RecipientUserID string        `json:"recipient_user_id"`
	State           DeliveryState `json:"state"`
	UpdatedAt       time.Time     `json:"updated_at"`
}

type Reaction struct {
	MessageID string    `json:"message_id"`
	UserID    string    `json:"user_id"`
	Emoji     string    `json:"emoji"`
	CreatedAt time.Time `json:"created_at"`
}

type ContactMatch struct {
	UserID      string `json:"user_id"`
	Email       string `json:"email"`
	DisplayName string `json:"display_name"`
	EmailHash   string `json:"email_hash"`
}
