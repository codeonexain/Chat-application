package httpapi

import (
	"encoding/json"
	"io"
	"net/http"
	"strconv"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func handleForward(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			MessageID      string `json:"message_id"`
			ConversationID string `json:"conversation_id"`
			ClientMessageID string `json:"client_message_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.MessageID == "" || req.ConversationID == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		msg, err := chat.Forward(r.Context(), UserID(r.Context()), DeviceID(r.Context()), req.MessageID, req.ConversationID, req.ClientMessageID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, msg)
	}
}

func handleStar(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Starred *bool `json:"starred"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		starred := true
		if req.Starred != nil {
			starred = *req.Starred
		}
		if err := chat.Star(r.Context(), UserID(r.Context()), chi.URLParam(r, "messageId"), starred); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"starred": starred})
	}
}

func handleListStarred(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		msgs, err := chat.ListStarred(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"messages": msgs})
	}
}

func handlePatchConversation(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			MutedMinutes *int  `json:"muted_minutes"`
			Unmute       bool  `json:"unmute"`
			Archived     *bool `json:"archived"`
			Pinned       *bool `json:"pinned"`
			Clear        bool  `json:"clear"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		id := chi.URLParam(r, "id")
		uid := UserID(r.Context())
		if req.Clear {
			if err := chat.ClearChat(r.Context(), uid, id); err != nil {
				writeError(w, r, mustLogger(r), mapServiceErr(err))
				return
			}
		}
		p := repository.MemberPrefsPatch{Archived: req.Archived, Pinned: req.Pinned, ClearMute: req.Unmute}
		if req.MutedMinutes != nil {
			t := time.Now().UTC().Add(time.Duration(*req.MutedMinutes) * time.Minute)
			p.MutedUntil = &t
		}
		if err := chat.PatchConversationPrefs(r.Context(), uid, id, p); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handlePresence(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		info, err := chat.PeerPresence(r.Context(), UserID(r.Context()), chi.URLParam(r, "userId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, info)
	}
}

func handleListMembers(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		members, err := chat.ListMembers(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		ids := make([]string, 0, len(members))
		for _, m := range members {
			ids = append(ids, m.UserID)
		}
		writeJSON(w, http.StatusOK, map[string]any{
			"members":    members,
			"member_ids": ids, // backward-compatible
		})
	}
}

func handlePatchGroup(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Title                *string `json:"title"`
			Description          *string `json:"description"`
			JoinApprovalRequired *bool   `json:"join_approval_required"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		err := chat.UpdateGroup(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), repository.GroupSettingsPatch{
			Title:                req.Title,
			Description:          req.Description,
			JoinApprovalRequired: req.JoinApprovalRequired,
		})
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleSetMemberRole(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Role string `json:"role"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		err := chat.SetMemberRole(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), chi.URLParam(r, "userId"), req.Role)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleTransferOwner(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			UserID string `json:"user_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.UserID == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		err := chat.TransferOwner(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.UserID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleCreateGroup(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Title   string   `json:"title"`
			Members []string `json:"member_ids"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := chat.CreateGroup(r.Context(), UserID(r.Context()), req.Title, req.Members)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, c)
	}
}

func handleGroupMember(chat *service.ChatService, add bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		convID := chi.URLParam(r, "id")
		uid := chi.URLParam(r, "userId")
		var err error
		if add {
			err = chat.AddGroupMember(r.Context(), UserID(r.Context()), convID, uid)
		} else {
			err = chat.RemoveGroupMember(r.Context(), UserID(r.Context()), convID, uid)
		}
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleLinkPreview(lp *service.LinkPreviewService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if lp == nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrUnavailable))
			return
		}
		var req struct {
			URL string `json:"url"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.URL == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		p, err := lp.Fetch(r.Context(), req.URL)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, p)
	}
}

func handleMediaCreate(media *service.MediaService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ContentType string `json:"content_type"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		m, err := media.CreateUpload(r.Context(), UserID(r.Context()), req.ContentType)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, m)
	}
}

func handleMediaUpload(media *service.MediaService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		size := r.ContentLength
		m, err := media.Upload(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), r.Body, size)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, m)
	}
}

func handleMediaComplete(media *service.MediaService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ByteSize int64 `json:"byte_size"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		m, err := media.Complete(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.ByteSize)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, m)
	}
}

func handleMediaGet(media *service.MediaService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		m, err := media.Get(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, m)
	}
}

func handleMediaDownload(media *service.MediaService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		rc, m, err := media.Open(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		defer rc.Close()
		w.Header().Set("Content-Type", m.ContentType)
		if m.ByteSize > 0 {
			w.Header().Set("Content-Length", strconv.FormatInt(m.ByteSize, 10))
		}
		w.WriteHeader(http.StatusOK)
		_, _ = io.Copy(w, rc)
	}
}

func handlePushRegister(push *service.PushService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Provider string `json:"provider"`
			Token    string `json:"token"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := push.Register(r.Context(), DeviceID(r.Context()), req.Provider, req.Token); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handlePushUnregister(push *service.PushService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := push.Unregister(r.Context(), DeviceID(r.Context())); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleE2EEBundlePut(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var b domain.DeviceKeyBundle
		if err := json.NewDecoder(r.Body).Decode(&b); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := e2ee.PutBundle(r.Context(), UserID(r.Context()), DeviceID(r.Context()), b); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleE2EEPrekeys(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Keys map[string]string `json:"keys"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		keys := map[int]string{}
		for k, v := range req.Keys {
			id, _ := strconv.Atoi(k)
			keys[id] = v
		}
		if err := e2ee.PutPrekeys(r.Context(), DeviceID(r.Context()), keys); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleE2EEUserBundle(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		b, err := e2ee.GetUserBundle(r.Context(), chi.URLParam(r, "userId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, b)
	}
}

func handleStatusPost(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Body                    string  `json:"body"`
			MediaID                 *string `json:"media_id"`
			MusicTitle              string  `json:"music_title"`
			MentionedConversationID *string `json:"mentioned_conversation_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		p, err := sc.PostStatus(r.Context(), UserID(r.Context()), req.Body, req.MediaID, req.MusicTitle, req.MentionedConversationID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, p)
	}
}

func handleStatusFeed(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := sc.Feed(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"statuses": list})
	}
}

func handleStatusView(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if err := sc.View(r.Context(), UserID(r.Context()), chi.URLParam(r, "id")); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleListCalls(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := sc.ListCalls(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"calls": list})
	}
}

func handleCallStart(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ConversationID string `json:"conversation_id"`
			Kind           string `json:"kind"`
			SDPOffer       string `json:"sdp_offer"`
			CalleeUserID   string `json:"callee_user_id"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := sc.StartCall(r.Context(), UserID(r.Context()), req.ConversationID, req.Kind, req.SDPOffer, req.CalleeUserID)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, c)
	}
}

func handleCallICE(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Candidate string `json:"candidate"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.Candidate == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := sc.TrickleICE(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Candidate); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleInviteCreate(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ExpiresAt        *time.Time `json:"expires_at"`
			MaxUses          *int       `json:"max_uses"`
			RequiresApproval bool       `json:"requires_approval"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		inv, err := chat.CreateInviteLink(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), repository.InviteCreateOpts{
			ExpiresAt:        req.ExpiresAt,
			MaxUses:          req.MaxUses,
			RequiresApproval: req.RequiresApproval,
		})
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, inv)
	}
}

func handleInviteRevoke(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		err := chat.RevokeInviteLink(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), chi.URLParam(r, "inviteId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleInviteList(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := chat.ListInviteLinks(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"invites": list})
	}
}

func handleInviteJoin(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Token string `json:"token"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil || req.Token == "" {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		convID, status, err := chat.JoinViaInvite(r.Context(), UserID(r.Context()), req.Token)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"conversation_id": convID, "status": status})
	}
}

func handleJoinRequests(chat *service.ChatService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ids, err := chat.ListJoinRequests(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"user_ids": ids})
	}
}

func handleJoinResolve(chat *service.ChatService, approve bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		err := chat.ResolveJoinRequest(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), chi.URLParam(r, "userId"), approve)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleE2EEBundlesList(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := e2ee.ListUserBundles(r.Context(), chi.URLParam(r, "userId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"bundles": list})
	}
}

func handleE2EEBundlesEncrypt(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := e2ee.BundlesForEncrypt(r.Context(), chi.URLParam(r, "userId"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"bundles": list})
	}
}

func handleConversationE2EE(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Required bool `json:"required"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := e2ee.SetConversationE2EE(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Required); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"e2ee_required": req.Required})
	}
}

func handleBackupCreate(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			ContentType string `json:"content_type"`
			Label       string `json:"label"`
		}
		_ = json.NewDecoder(r.Body).Decode(&req)
		b, err := e2ee.CreateBackup(r.Context(), UserID(r.Context()), DeviceID(r.Context()), req.ContentType, req.Label)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, b)
	}
}

func handleBackupUpload(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		b, err := e2ee.UploadBackup(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), r.Body, r.ContentLength)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, b)
	}
}

func handleBackupDownload(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		rc, b, err := e2ee.OpenBackup(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		defer rc.Close()
		w.Header().Set("Content-Type", b.ContentType)
		if b.ByteSize > 0 {
			w.Header().Set("Content-Length", strconv.FormatInt(b.ByteSize, 10))
		}
		w.WriteHeader(http.StatusOK)
		_, _ = io.Copy(w, rc)
	}
}

func handleBackupList(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		list, err := e2ee.ListBackups(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]any{"backups": list})
	}
}

func handleBackupLatest(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		b, err := e2ee.LatestBackup(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, b)
	}
}

func handleSafetyAck(e2ee *service.E2EEService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			PeerUserID  string `json:"peer_user_id"`
			Fingerprint string `json:"fingerprint"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := e2ee.AckSafetyNumber(r.Context(), UserID(r.Context()), req.PeerUserID, req.Fingerprint); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}

func handleReport(safety *service.SafetyService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			TargetUserID    *string `json:"target_user_id"`
			TargetMessageID *string `json:"target_message_id"`
			Reason          string  `json:"reason"`
			Detail          string  `json:"detail"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		rep, err := safety.Report(r.Context(), UserID(r.Context()), req.TargetUserID, req.TargetMessageID, req.Reason, req.Detail)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusCreated, rep)
	}
}

func handleAccountExport(safety *service.SafetyService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		raw, err := safety.Export(r.Context(), UserID(r.Context()))
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write(raw)
	}
}

func handleCallUpdate(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Status    string `json:"status"`
			SDPAnswer string `json:"sdp_answer"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		c, err := sc.AnswerCall(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Status, req.SDPAnswer)
		if err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, c)
	}
}

func handleDisappearing(sc *service.StatusCallService) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Seconds int `json:"seconds"`
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(service.ErrValidation))
			return
		}
		if err := sc.SetDisappearing(r.Context(), UserID(r.Context()), chi.URLParam(r, "id"), req.Seconds); err != nil {
			writeError(w, r, mustLogger(r), mapServiceErr(err))
			return
		}
		writeJSON(w, http.StatusOK, map[string]string{"status": "ok"})
	}
}
