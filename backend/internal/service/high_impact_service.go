package service

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

type HighImpactService struct {
	repo  *repository.HighImpactRepo
	chat  *ChatService
	calls *StatusCallService
	comm  *CommunityService
	chanl *ChannelService
	hub   *realtime.Hub
}

func NewHighImpactService(
	repo *repository.HighImpactRepo,
	chat *ChatService,
	calls *StatusCallService,
	comm *CommunityService,
	chanl *ChannelService,
	hub *realtime.Hub,
) *HighImpactService {
	return &HighImpactService{repo: repo, chat: chat, calls: calls, comm: comm, chanl: chanl, hub: hub}
}

// --- Lists ---

func (s *HighImpactService) CreateList(ctx context.Context, userID, name string, conversationIDs []string) (domain.ChatList, error) {
	name = strings.TrimSpace(name)
	if utf8.RuneCountInString(name) < 1 || utf8.RuneCountInString(name) > 40 {
		return domain.ChatList{}, ErrValidation
	}
	for _, cid := range conversationIDs {
		ok, err := s.chat.chat.IsMember(ctx, cid, userID)
		if err != nil || !ok {
			return domain.ChatList{}, ErrForbidden
		}
	}
	list := domain.ChatList{
		ID: uuid.NewString(), UserID: userID, Name: name,
		CreatedAt: time.Now().UTC(), Members: conversationIDs, Count: len(conversationIDs),
	}
	if err := s.repo.CreateList(ctx, list, conversationIDs); err != nil {
		return domain.ChatList{}, err
	}
	return list, nil
}

func (s *HighImpactService) Lists(ctx context.Context, userID string) ([]domain.ChatList, error) {
	return s.repo.ListLists(ctx, userID)
}

func (s *HighImpactService) ListConversations(ctx context.Context, userID, listID string) ([]string, error) {
	return s.repo.ListConversationIDs(ctx, listID, userID)
}

func (s *HighImpactService) DeleteList(ctx context.Context, userID, listID string) error {
	return s.repo.DeleteList(ctx, listID, userID)
}

// --- Scheduled ---

func (s *HighImpactService) ScheduleMessage(ctx context.Context, userID, conversationID, body string, runAt time.Time) (domain.ScheduledMessage, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ScheduledMessage{}, ErrForbidden
	}
	body = strings.TrimSpace(body)
	if body == "" || runAt.Before(time.Now().UTC().Add(30*time.Second)) {
		return domain.ScheduledMessage{}, ErrValidation
	}
	m := domain.ScheduledMessage{
		ID: uuid.NewString(), UserID: userID, ConversationID: conversationID,
		Body: body, MessageType: "text", RunAt: runAt.UTC(), Status: "pending",
		CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateScheduledMessage(ctx, m); err != nil {
		return domain.ScheduledMessage{}, err
	}
	return m, nil
}

func (s *HighImpactService) ListScheduledMessages(ctx context.Context, userID string) ([]domain.ScheduledMessage, error) {
	return s.repo.ListScheduledMessages(ctx, userID)
}

func (s *HighImpactService) CancelScheduledMessage(ctx context.Context, userID, id string) error {
	return s.repo.CancelScheduledMessage(ctx, id, userID)
}

func (s *HighImpactService) ScheduleCall(ctx context.Context, userID, conversationID, kind string, runAt time.Time) (domain.ScheduledCall, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.ScheduledCall{}, ErrForbidden
	}
	if kind != "voice" && kind != "video" {
		return domain.ScheduledCall{}, ErrValidation
	}
	if runAt.Before(time.Now().UTC().Add(time.Minute)) {
		return domain.ScheduledCall{}, ErrValidation
	}
	c := domain.ScheduledCall{
		ID: uuid.NewString(), UserID: userID, ConversationID: conversationID,
		Kind: kind, RunAt: runAt.UTC(), Status: "pending", CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateScheduledCall(ctx, c); err != nil {
		return domain.ScheduledCall{}, err
	}
	return c, nil
}

func (s *HighImpactService) ListScheduledCalls(ctx context.Context, userID string) ([]domain.ScheduledCall, error) {
	return s.repo.ListScheduledCalls(ctx, userID)
}

func (s *HighImpactService) CancelScheduledCall(ctx context.Context, userID, id string) error {
	return s.repo.CancelScheduledCall(ctx, id, userID)
}

// FlushDueScheduled sends pending scheduled messages that are due (called from API ticker or request).
func (s *HighImpactService) FlushDueScheduled(ctx context.Context) (int, error) {
	due, err := s.repo.DueScheduledMessages(ctx, time.Now().UTC(), 20)
	if err != nil {
		return 0, err
	}
	n := 0
	for _, m := range due {
		msg, err := s.chat.Send(ctx, SendInput{
			ConversationID:  m.ConversationID,
			SenderID:        m.UserID,
			Body:            m.Body,
			MessageType:     m.MessageType,
			ClientMessageID: "sched-" + m.ID,
		})
		if err != nil {
			continue
		}
		_ = s.repo.MarkScheduledSent(ctx, m.ID, msg.ID)
		n++
	}
	return n, nil
}

// --- Events ---

func (s *HighImpactService) CreateEvent(ctx context.Context, userID, communityID, title, description string, startsAt time.Time, endsAt *time.Time) (domain.CommunityEvent, error) {
	if _, err := s.comm.Get(ctx, userID, communityID); err != nil {
		return domain.CommunityEvent{}, err
	}
	title = strings.TrimSpace(title)
	if title == "" || startsAt.Before(time.Now().UTC()) {
		return domain.CommunityEvent{}, ErrValidation
	}
	e := domain.CommunityEvent{
		ID: uuid.NewString(), CommunityID: communityID, CreatorID: userID,
		Title: title, Description: strings.TrimSpace(description),
		StartsAt: startsAt.UTC(), EndsAt: endsAt, CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateEvent(ctx, e); err != nil {
		return domain.CommunityEvent{}, err
	}
	return e, nil
}

func (s *HighImpactService) ListEvents(ctx context.Context, userID, communityID string) ([]domain.CommunityEvent, error) {
	if _, err := s.comm.Get(ctx, userID, communityID); err != nil {
		return nil, err
	}
	return s.repo.ListEvents(ctx, communityID, userID)
}

func (s *HighImpactService) RSVPEvent(ctx context.Context, userID, eventID, response string) error {
	if response != "going" && response != "maybe" && response != "cant" {
		return ErrValidation
	}
	return s.repo.RSVP(ctx, eventID, userID, response)
}

func (s *HighImpactService) Announce(ctx context.Context, userID, communityID, body string) (domain.CommunityAnnouncement, error) {
	detail, err := s.comm.Get(ctx, userID, communityID)
	if err != nil {
		return domain.CommunityAnnouncement{}, err
	}
	if detail.MyRole != "owner" && detail.MyRole != "admin" {
		return domain.CommunityAnnouncement{}, ErrForbidden
	}
	body = strings.TrimSpace(body)
	if body == "" {
		return domain.CommunityAnnouncement{}, ErrValidation
	}
	a := domain.CommunityAnnouncement{
		ID: uuid.NewString(), CommunityID: communityID, AuthorID: userID,
		Body: body, CreatedAt: time.Now().UTC(),
	}
	if err := s.repo.CreateAnnouncement(ctx, a); err != nil {
		return domain.CommunityAnnouncement{}, err
	}
	if s.hub != nil {
		raw, _ := json.Marshal(a)
		members := make([]string, 0, len(detail.Members))
		for _, m := range detail.Members {
			members = append(members, m.UserID)
		}
		_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "community.announcement", Payload: raw})
	}
	return a, nil
}

func (s *HighImpactService) ListAnnouncements(ctx context.Context, userID, communityID string) ([]domain.CommunityAnnouncement, error) {
	if _, err := s.comm.Get(ctx, userID, communityID); err != nil {
		return nil, err
	}
	return s.repo.ListAnnouncements(ctx, communityID)
}

// --- Voice rooms ---

func (s *HighImpactService) StartVoiceRoom(ctx context.Context, userID, conversationID, title string) (domain.VoiceRoom, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.VoiceRoom{}, ErrForbidden
	}
	if title == "" {
		title = "Voice chat"
	}
	room := domain.VoiceRoom{
		ID: uuid.NewString(), ConversationID: conversationID, CreatedBy: userID,
		Title: title, Status: "open", CreatedAt: time.Now().UTC(),
		Participants: []string{userID},
	}
	if err := s.repo.CreateVoiceRoom(ctx, room); err != nil {
		return domain.VoiceRoom{}, err
	}
	if s.hub != nil {
		members, _ := s.chat.chat.MemberIDs(ctx, conversationID)
		raw, _ := json.Marshal(room)
		_ = s.hub.SendToUsers(members, realtime.Envelope{Type: "voice_room.open", Payload: raw})
	}
	return room, nil
}

func (s *HighImpactService) JoinVoiceRoom(ctx context.Context, userID, roomID string) (domain.VoiceRoom, error) {
	room, err := s.repo.VoiceRoomByID(ctx, roomID)
	if err == repository.ErrNotFound {
		return domain.VoiceRoom{}, ErrNotFound
	}
	if err != nil {
		return domain.VoiceRoom{}, err
	}
	ok, err := s.chat.chat.IsMember(ctx, room.ConversationID, userID)
	if err != nil || !ok {
		return domain.VoiceRoom{}, ErrForbidden
	}
	if room.Status != "open" {
		return domain.VoiceRoom{}, ErrValidation
	}
	if err := s.repo.JoinVoiceRoom(ctx, roomID, userID); err != nil {
		return domain.VoiceRoom{}, err
	}
	return s.repo.VoiceRoomByID(ctx, roomID)
}

func (s *HighImpactService) VoiceRoomForConversation(ctx context.Context, userID, conversationID string) (domain.VoiceRoom, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.VoiceRoom{}, ErrForbidden
	}
	room, err := s.repo.ActiveVoiceRoom(ctx, conversationID)
	if err == repository.ErrNotFound {
		return domain.VoiceRoom{}, ErrNotFound
	}
	return room, err
}

func (s *HighImpactService) LeaveVoiceRoom(ctx context.Context, userID, roomID string) error {
	return s.repo.LeaveVoiceRoom(ctx, roomID, userID)
}

func (s *HighImpactService) CloseVoiceRoom(ctx context.Context, userID, roomID string) error {
	return s.repo.CloseVoiceRoom(ctx, roomID, userID)
}

// --- Group calls / links ---

func (s *HighImpactService) StartGroupCall(ctx context.Context, userID, conversationID, kind, sdpOffer string) (CallStartResult, error) {
	if kind != "voice" && kind != "video" {
		return CallStartResult{}, ErrValidation
	}
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return CallStartResult{}, ErrForbidden
	}
	members, err := s.chat.chat.MemberIDs(ctx, conversationID)
	if err != nil {
		return CallStartResult{}, err
	}
	callee := userID
	for _, m := range members {
		if m != userID {
			callee = m
			break
		}
	}
	res, err := s.calls.StartCall(ctx, userID, conversationID, kind, sdpOffer, callee)
	if err != nil {
		return CallStartResult{}, err
	}
	_ = s.repo.MarkGroupCall(ctx, res.ID)
	_ = s.repo.AddCallParticipant(ctx, res.ID, userID, "caller", "accepted")
	for _, m := range members {
		if m == userID {
			continue
		}
		_ = s.repo.AddCallParticipant(ctx, res.ID, m, "callee", "ringing")
		if s.hub != nil {
			raw, _ := json.Marshal(map[string]any{
				"id": res.ID, "conversation_id": conversationID, "caller_id": userID,
				"kind": kind, "is_group": true, "sdp_offer": sdpOffer,
			})
			_ = s.hub.SendToUsers([]string{m}, realtime.Envelope{Type: "call.invite", Payload: raw})
		}
	}
	return res, nil
}

func (s *HighImpactService) CreateCallLink(ctx context.Context, userID, conversationID, kind string) (domain.CallLinkResult, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return domain.CallLinkResult{}, ErrForbidden
	}
	if kind != "voice" && kind != "video" {
		return domain.CallLinkResult{}, ErrValidation
	}
	return s.createLinkCallDirect(ctx, userID, conversationID, kind)
}

func (s *HighImpactService) createLinkCallDirect(ctx context.Context, userID, conversationID, kind string) (domain.CallLinkResult, error) {
	// Fallback when StartCall validation blocks self-callee for link rooms.
	token := randomToken(8)
	c := domain.CallSession{
		ID: uuid.NewString(), ConversationID: conversationID, CallerID: userID, CalleeID: userID,
		Kind: kind, Status: "ringing", CreatedAt: time.Now().UTC(),
	}
	offer := "relay-link-offer"
	c.SDPOffer = &offer
	if err := s.calls.repo.CreateCall(ctx, c); err != nil {
		return domain.CallLinkResult{}, err
	}
	_ = s.repo.SetCallLink(ctx, c.ID, token)
	_ = s.repo.AddCallParticipant(ctx, c.ID, userID, "caller", "accepted")
	return domain.CallLinkResult{
		CallID: c.ID, LinkToken: token, Kind: kind,
		LinkURL: "relay://call?token=" + token,
	}, nil
}

func (s *HighImpactService) JoinCallLink(ctx context.Context, userID, token string) (domain.CallSession, error) {
	c, err := s.repo.CallByLink(ctx, token)
	if err != nil {
		return domain.CallSession{}, ErrNotFound
	}
	ok, err := s.chat.chat.IsMember(ctx, c.ConversationID, userID)
	if err != nil || !ok {
		return domain.CallSession{}, ErrForbidden
	}
	_ = s.repo.AddCallParticipant(ctx, c.ID, userID, "joined", "accepted")
	if s.hub != nil {
		raw, _ := json.Marshal(map[string]string{
			"call_id": c.ID, "user_id": userID, "status": "joined",
		})
		_ = s.hub.SendToUsers([]string{c.CallerID}, realtime.Envelope{Type: "call.participant", Payload: raw})
	}
	return c, nil
}

// --- Channel react + media post helper ---

func (s *HighImpactService) ReactChannelPost(ctx context.Context, userID, postID, emoji string) (map[string]int, error) {
	emoji = strings.TrimSpace(emoji)
	if emoji == "" || utf8.RuneCountInString(emoji) > 8 {
		return nil, ErrValidation
	}
	if err := s.repo.ReactChannelPost(ctx, postID, userID, emoji); err != nil {
		return nil, err
	}
	return s.repo.ChannelPostReactions(ctx, postID)
}

// --- Companion sync ---

func (s *HighImpactService) CompanionSync(ctx context.Context, userID, deviceID string, afterSeq int64) (map[string]any, error) {
	cursor, _ := s.repo.SyncCursor(ctx, deviceID)
	if afterSeq < cursor {
		afterSeq = cursor
	}
	// Reuse chat sync — return conversations + instruct client to pull messages.
	convs, err := s.chat.ListConversations(ctx, userID)
	if err != nil {
		return nil, err
	}
	maxSeq := afterSeq
	for _, c := range convs {
		if int64(c.LastSeq) > maxSeq {
			maxSeq = int64(c.LastSeq)
		}
	}
	_ = s.repo.UpsertSyncCursor(ctx, deviceID, userID, maxSeq)
	return map[string]any{
		"after_seq":     afterSeq,
		"cursor":        maxSeq,
		"conversations": convs,
	}, nil
}

// --- Storage ---

func (s *HighImpactService) ClearMedia(ctx context.Context, userID, conversationID string) (int64, error) {
	ok, err := s.chat.chat.IsMember(ctx, conversationID, userID)
	if err != nil || !ok {
		return 0, ErrForbidden
	}
	return s.repo.ClearConversationMedia(ctx, conversationID, userID)
}

func randomToken(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}
