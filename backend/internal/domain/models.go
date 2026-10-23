package domain

import "time"

type UserStatus string

const (
	UserActive          UserStatus = "active"
	UserBanned          UserStatus = "banned"
	UserPendingDeletion UserStatus = "pending_deletion"
	UserDeleted         UserStatus = "deleted"
)

type User struct {
	ID                 string     `json:"id"`
	Email              string     `json:"email"`
	DisplayName        string     `json:"display_name"`
	PasswordHash       string     `json:"-"`
	Bio                string     `json:"bio"`
	Status             UserStatus `json:"status"`
	Locale             string     `json:"locale"`
	Timezone           string     `json:"timezone"`
	CreatedAt          time.Time  `json:"created_at"`
	DeletedAt          *time.Time `json:"deleted_at,omitempty"`
	DeletionGraceUntil *time.Time `json:"deletion_grace_until,omitempty"`
}

type Profile struct {
	UserID      string    `json:"user_id"`
	DisplayName string    `json:"display_name"`
	About       string    `json:"about"`
	AvatarURL   *string   `json:"avatar_url,omitempty"`
	UpdatedAt   time.Time `json:"updated_at"`
}

type PrivacySettings struct {
	UserID                 string    `json:"user_id"`
	LastSeenVisibility     string    `json:"last_seen_visibility"`
	ReadReceiptsEnabled    bool      `json:"read_receipts_enabled"`
	ProfilePhotoVisibility string    `json:"profile_photo_visibility"`
	AddPermission          string    `json:"add_permission"`
	UpdatedAt              time.Time `json:"updated_at"`
}

type Device struct {
	ID         string     `json:"id"`
	UserID     string     `json:"user_id"`
	Platform   string     `json:"platform"`
	DeviceName string     `json:"device_name"`
	AppVersion string     `json:"app_version"`
	Status     string     `json:"status"`
	LastSeenAt time.Time  `json:"last_seen_at"`
	CreatedAt  time.Time  `json:"created_at"`
	RevokedAt  *time.Time `json:"revoked_at,omitempty"`
}

type RefreshToken struct {
	ID         string
	UserID     string
	DeviceID   string
	FamilyID   string
	TokenHash  string
	ExpiresAt  time.Time
	RevokedAt  *time.Time
	ReplacedBy *string
	CreatedAt  time.Time
}

type Block struct {
	BlockerID string    `json:"blocker_id"`
	BlockedID string    `json:"blocked_id"`
	CreatedAt time.Time `json:"created_at"`
}

type Conversation struct {
	ID        string    `json:"id"`
	Title     string    `json:"title"`
	CreatedAt time.Time `json:"created_at"`
}

type Message struct {
	ID             string    `json:"id"`
	ConversationID string    `json:"conversation_id"`
	SenderID       string    `json:"sender_id"`
	Body           string    `json:"body"`
	CreatedAt      time.Time `json:"created_at"`
}
