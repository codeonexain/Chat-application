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
	PeerUserID           string     `json:"peer_user_id,omitempty"`
	PeerName             string     `json:"peer_name,omitempty"`
	LastMessage          string     `json:"last_message,omitempty"`
	LastMessageType      string     `json:"last_message_type,omitempty"`
	LastSenderID         string     `json:"last_sender_id,omitempty"`
	LastDeliveryState    string     `json:"last_delivery_state,omitempty"`
	LastSeq              int64      `json:"last_seq,omitempty"`
	UnreadCount          int64      `json:"unread_count,omitempty"`
	MutedUntil           *time.Time `json:"muted_until,omitempty"`
	ArchivedAt           *time.Time `json:"archived_at,omitempty"`
	PinnedAt             *time.Time `json:"pinned_at,omitempty"`
	MemberRole           string     `json:"member_role,omitempty"`
	Description          string     `json:"description,omitempty"`
	E2EERequired         bool       `json:"e2ee_required,omitempty"`
	JoinApprovalRequired bool       `json:"join_approval_required,omitempty"`
}

// MessageSearchHit is a cross-conversation plaintext search result.
type MessageSearchHit struct {
	MessageID        string    `json:"message_id"`
	ConversationID   string    `json:"conversation_id"`
	ConversationTitle string   `json:"conversation_title"`
	SenderID         string    `json:"sender_id"`
	Body             string    `json:"body"`
	Seq              int64     `json:"seq"`
	CreatedAt        time.Time `json:"created_at"`
	MessageType      string    `json:"message_type,omitempty"`
}

type GroupMember struct {
	UserID string `json:"user_id"`
	Role   string `json:"role"`
}

type ReplyPreview struct {
	ID        string `json:"id"`
	SenderID  string `json:"sender_id"`
	Body      string `json:"body"`
	Deleted   bool   `json:"deleted"`
}

type Message struct {
	ID                   string        `json:"id"`
	ConversationID       string        `json:"conversation_id"`
	SenderID             string        `json:"sender_id"`
	SenderDeviceID       *string       `json:"sender_device_id,omitempty"`
	ClientMessageID      *string       `json:"client_message_id,omitempty"`
	Seq                  int64         `json:"seq"`
	Body                 string        `json:"body"`
	Envelope             []byte        `json:"envelope,omitempty"`
	ReplyToID            *string       `json:"reply_to_id,omitempty"`
	ReplyPreview         *ReplyPreview `json:"reply_preview,omitempty"`
	ForwardedFromID      *string       `json:"forwarded_from_id,omitempty"`
	Forwarded            bool          `json:"forwarded,omitempty"`
	EditedAt             *time.Time    `json:"edited_at,omitempty"`
	DeletedForEveryoneAt *time.Time    `json:"deleted_for_everyone_at,omitempty"`
	CreatedAt            time.Time     `json:"created_at"`
	DeliveryState        DeliveryState `json:"delivery_state,omitempty"`
	Starred              bool          `json:"starred,omitempty"`
	Reactions            []Reaction    `json:"reactions,omitempty"`
	MessageType          string        `json:"message_type,omitempty"`
	MediaID              *string       `json:"media_id,omitempty"`
	ExpiresAt            *time.Time    `json:"expires_at,omitempty"`
	ViewOnce             bool          `json:"view_once,omitempty"`
	PollOptions          []PollOption  `json:"poll_options,omitempty"`
	MentionedUserIDs     []string      `json:"mentioned_user_ids,omitempty"`
	LinkPreviewID        *string       `json:"link_preview_id,omitempty"`
	LinkPreview          *LinkPreview  `json:"link_preview,omitempty"`
}

type PollOption struct {
	ID       string `json:"id"`
	Label    string `json:"label"`
	Position int    `json:"position"`
	Votes    int64  `json:"votes"`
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

type PresenceInfo struct {
	UserID    string     `json:"user_id"`
	Online    bool       `json:"online"`
	LastSeen  *time.Time `json:"last_seen,omitempty"`
	Typing    bool       `json:"typing,omitempty"`
}

type MediaObject struct {
	ID          string    `json:"id"`
	OwnerUserID string    `json:"owner_user_id"`
	StorageKey  string    `json:"storage_key"`
	ContentType string    `json:"content_type"`
	ByteSize    int64     `json:"byte_size"`
	SHA256      string    `json:"sha256,omitempty"`
	Status      string    `json:"status"`
	UploadURL   string    `json:"upload_url,omitempty"`
	DownloadURL string    `json:"download_url,omitempty"`
	CreatedAt   time.Time `json:"created_at"`
}

type LinkPreview struct {
	ID           string    `json:"id"`
	URLHash      string    `json:"url_hash,omitempty"`
	CanonicalURL string    `json:"canonical_url"`
	Title        string    `json:"title"`
	Description  string    `json:"description"`
	ImageURL     string    `json:"image_url,omitempty"`
	Status       string    `json:"status"`
	FetchedAt    time.Time `json:"fetched_at"`
	ExpiresAt    time.Time `json:"expires_at"`
}

type StatusPost struct {
	ID                       string    `json:"id"`
	UserID                   string    `json:"user_id"`
	Body                     string    `json:"body"`
	MediaID                  *string   `json:"media_id,omitempty"`
	MusicTitle               string    `json:"music_title,omitempty"`
	MentionedConversationID  *string   `json:"mentioned_conversation_id,omitempty"`
	CreatedAt                time.Time `json:"created_at"`
	ExpiresAt                time.Time `json:"expires_at"`
	ViewCount                int64     `json:"view_count,omitempty"`
}

type CallSession struct {
	ID             string     `json:"id"`
	ConversationID string     `json:"conversation_id"`
	CallerID       string     `json:"caller_id"`
	CalleeID       string     `json:"callee_id"`
	Kind           string     `json:"kind"`
	Status         string     `json:"status"`
	SDPOffer        *string    `json:"sdp_offer,omitempty"`
	SDPAnswer      *string    `json:"sdp_answer,omitempty"`
	CreatedAt      time.Time  `json:"created_at"`
	EndedAt        *time.Time `json:"ended_at,omitempty"`
}

type DeviceKeyBundle struct {
	DeviceID       string    `json:"device_id"`
	IdentityKey    string    `json:"identity_key"`
	SignedPrekeyID int       `json:"signed_prekey_id"`
	SignedPrekey   string    `json:"signed_prekey"`
	SignedPrekeySig string   `json:"signed_prekey_sig"`
	RegistrationID int       `json:"registration_id"`
	UpdatedAt      time.Time `json:"updated_at"`
	OneTimePrekey  *struct {
		KeyID     int    `json:"key_id"`
		PublicKey string `json:"public_key"`
	} `json:"one_time_prekey,omitempty"`
}
