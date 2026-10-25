package domain

import "time"

type Community struct {
	ID          string    `json:"id"`
	Name        string    `json:"name"`
	Description string    `json:"description"`
	OwnerID     string    `json:"owner_id"`
	CreatedAt   time.Time `json:"created_at"`
	MemberCount int       `json:"member_count,omitempty"`
	GroupCount  int       `json:"group_count,omitempty"`
	MyRole      string    `json:"my_role,omitempty"`
}

type CommunityMember struct {
	UserID   string    `json:"user_id"`
	Role     string    `json:"role"`
	JoinedAt time.Time `json:"joined_at"`
	Name     string    `json:"name,omitempty"`
}

type CommunityGroup struct {
	ConversationID string    `json:"conversation_id"`
	Title          string    `json:"title"`
	AddedAt        time.Time `json:"added_at"`
}

type CommunityDetail struct {
	Community
	Members []CommunityMember `json:"members"`
	Groups  []CommunityGroup  `json:"groups"`
}

type StickerPack struct {
	ID        string    `json:"id"`
	Name      string    `json:"name"`
	Publisher string    `json:"publisher"`
	Stickers  []Sticker `json:"stickers,omitempty"`
}

type Sticker struct {
	ID        string `json:"id"`
	PackID    string `json:"pack_id"`
	Emoji     string `json:"emoji"`
	ImageURL  string `json:"image_url,omitempty"`
	SortOrder int    `json:"sort_order"`
}

type GIFResult struct {
	ID       string `json:"id"`
	Title    string `json:"title"`
	PreviewURL string `json:"preview_url"`
	URL      string `json:"url"`
	Width    int    `json:"width,omitempty"`
	Height   int    `json:"height,omitempty"`
}

type DeviceLinkCode struct {
	Code      string    `json:"code"`
	ExpiresAt time.Time `json:"expires_at"`
	QRPayload string    `json:"qr_payload"`
}

type Channel struct {
	ID            string    `json:"id"`
	OwnerID       string    `json:"owner_id"`
	Name          string    `json:"name"`
	Handle        string    `json:"handle"`
	Description   string    `json:"description"`
	CreatedAt     time.Time `json:"created_at"`
	FollowerCount int       `json:"follower_count,omitempty"`
	Following     bool      `json:"following,omitempty"`
	IsOwner       bool      `json:"is_owner,omitempty"`
}

type ChannelPost struct {
	ID        string         `json:"id"`
	ChannelID string         `json:"channel_id"`
	AuthorID  string         `json:"author_id"`
	Body      string         `json:"body"`
	MediaID   *string        `json:"media_id,omitempty"`
	CreatedAt time.Time      `json:"created_at"`
	Reactions map[string]int `json:"reactions,omitempty"`
}
