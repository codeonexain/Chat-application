package domain

import "time"

type ConversationPrivacy struct {
	ConversationID      string    `json:"conversation_id"`
	Restricted          bool      `json:"restricted"`
	BlockExport         bool      `json:"block_export"`
	BlockLinkedDevices  bool      `json:"block_linked_devices"`
	DisableAI           bool      `json:"disable_ai"`
	PreventGallerySave  bool      `json:"prevent_gallery_save"`
	UpdatedAt           time.Time `json:"updated_at"`
}

type ThemePreset struct {
	Key          string `json:"key"`
	Name         string `json:"name"`
	WallpaperURL string `json:"wallpaper_url"`
	BubbleMine   string `json:"bubble_mine"`
	BubbleTheirs string `json:"bubble_theirs"`
	Accent       string `json:"accent"`
	Pattern      string `json:"pattern"`
}

type TransferPackage struct {
	ID        string         `json:"id"`
	Code      string         `json:"code,omitempty"` // plaintext only at create
	CodeHint  string         `json:"code_hint"`
	Status    string         `json:"status"`
	CreatedAt time.Time      `json:"created_at"`
	ExpiresAt time.Time      `json:"expires_at"`
	Payload   map[string]any `json:"payload,omitempty"`
}

type ConversationHighlight struct {
	ID             string    `json:"id"`
	ConversationID string    `json:"conversation_id"`
	MessageID      string    `json:"message_id"`
	CreatedBy      string    `json:"created_by"`
	Note           string    `json:"note"`
	CreatedAt      time.Time `json:"created_at"`
	BodyPreview    string    `json:"body_preview,omitempty"`
}

type GroupOnline struct {
	ConversationID string   `json:"conversation_id"`
	OnlineCount    int      `json:"online_count"`
	OnlineUserIDs  []string `json:"online_user_ids"`
	MemberCount    int      `json:"member_count"`
}

type StickerMakerItem struct {
	ID             string    `json:"id"`
	UserID         string    `json:"user_id"`
	Kind           string    `json:"kind"`
	SourceMediaID  *string   `json:"source_media_id,omitempty"`
	ResultMediaID  *string   `json:"result_media_id,omitempty"`
	ImageURL       string    `json:"image_url"`
	Emoji          string    `json:"emoji"`
	Frames         int       `json:"frames"`
	Status         string    `json:"status"`
	CreatedAt      time.Time `json:"created_at"`
}

type PollVotersResult struct {
	MessageID string              `json:"message_id"`
	Options   []PollOptionVoters  `json:"options"`
}

type PollOptionVoters struct {
	OptionID string   `json:"option_id"`
	Label    string   `json:"label"`
	Votes    int64    `json:"votes"`
	UserIDs  []string `json:"user_ids"`
}
