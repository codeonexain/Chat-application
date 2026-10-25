package httpapi

import (
	"log/slog"
	"net/http"

	"github.com/go-chi/chi/v5"
	"github.com/relay/chat/internal/config"
	"github.com/relay/chat/internal/platform/health"
	"github.com/relay/chat/internal/platform/ratelimit"
	"github.com/relay/chat/internal/platform/wsticket"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/service"
)

const APIVersion = "1.7.0"

type Dependencies struct {
	Config       config.Config
	Logger       *slog.Logger
	Health       *health.Registry
	Limiter      *ratelimit.Limiter
	OpenAPIPath  string
	Auth         *service.AuthService
	Account      *service.AccountService
	Chat         *service.ChatService
	Media        *service.MediaService
	LinkPreview  *service.LinkPreviewService
	Push         *service.PushService
	E2EE         *service.E2EEService
	StatusCall   *service.StatusCallService
	Safety       *service.SafetyService
	Communities  *service.CommunityService
	Stickers     *service.StickerService
	Channels     *service.ChannelService
	HighImpact   *service.HighImpactService
	MediumImpact *service.MediumImpactService
	Polish       *service.PolishService
	Hub          *realtime.Hub
	Presence     *realtime.PresenceStore
	Tickets      *wsticket.Store
}

func NewRouter(deps Dependencies) http.Handler {
	r := chi.NewRouter()
	for _, mw := range MiddlewareStack(deps.Config, deps.Logger, deps.Limiter, deps.Health) {
		r.Use(mw)
	}
	r.Use(InjectLogger(deps.Logger))

	r.Get("/", func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/docs", http.StatusFound)
	})
	r.Get("/healthz", handleLive(deps.Health))
	r.Get("/readyz", handleReady(deps.Health))
	r.Get("/v1/meta", handleMeta(APIVersion, deps.Config.AppEnv, deps.Hub))
	r.Get("/openapi.yaml", handleOpenAPI(deps.OpenAPIPath))
	r.Get("/docs", handleSwaggerUI())
	r.Get("/docs/", handleSwaggerUI())
	r.Get("/swagger", handleSwaggerUI())

	if deps.Tickets != nil && deps.Hub != nil && deps.Chat != nil {
		r.Get("/v1/ws", handleWebSocket(deps.Tickets, deps.Hub, deps.Presence, deps.Chat, deps.StatusCall, deps.Config.WSAllowOrigin, deps.Logger, deps.Health))
	}

	if deps.Auth != nil && deps.Account != nil {
		r.Route("/v1", func(r chi.Router) {
			r.Post("/auth/signup", handleSignUp(deps.Auth))
			r.Post("/auth/signin", handleSignIn(deps.Auth))
			r.Post("/auth/token/refresh", handleRefresh(deps.Auth))
			r.Post("/auth/password/forgot", handleForgotPassword(deps.Auth))
			r.Post("/auth/password/reset", handleResetPassword(deps.Auth))
			r.Post("/auth/device-link", handleDeviceLinkRedeem(deps.Auth))
			r.Post("/auth/otp/request", handleOTPRequest(deps.Auth))
			r.Post("/auth/otp/signup", handleOTPSignup(deps.Auth))
			r.Post("/auth/otp/signin", handleOTPSignIn(deps.Auth))

			r.Group(func(r chi.Router) {
				r.Use(RequireAuth(deps.Auth))
				r.Post("/auth/logout", handleLogout(deps.Auth))
				r.Post("/auth/logout-all", handleLogoutAll(deps.Auth))
				r.Post("/auth/password/change", handleChangePassword(deps.Auth))
				r.Post("/auth/otp/verify-email", handleOTPVerifyEmail(deps.Auth))
				r.Delete("/account", handleDeleteAccount(deps.Auth))

				r.Get("/me/profile", handleGetProfile(deps.Account))
				r.Patch("/me/profile", handlePatchProfile(deps.Account))
				r.Get("/me/privacy", handleGetPrivacy(deps.Account))
				r.Patch("/me/privacy", handlePatchPrivacy(deps.Account))

				r.Get("/devices", handleListDevices(deps.Account))
				r.Delete("/devices/{id}", handleRevokeDevice(deps.Account))
				r.Post("/devices/link-code", handleDeviceLinkCreate(deps.Auth))

				r.Get("/blocks", handleListBlocks(deps.Account))
				r.Post("/blocks", handleBlock(deps.Account))
				r.Delete("/blocks/{userId}", handleUnblock(deps.Account))

				if deps.Chat != nil {
					r.Post("/contacts/discover", handleDiscover(deps.Chat))
					r.Get("/conversations", handleListConversations(deps.Chat))
					r.Post("/conversations/direct", handleCreateDirect(deps.Chat))
					r.Post("/conversations/groups", handleCreateGroup(deps.Chat))
					r.Patch("/conversations/{id}", handlePatchConversation(deps.Chat))
					r.Patch("/conversations/{id}/group", handlePatchGroup(deps.Chat))
					r.Post("/conversations/{id}/transfer-owner", handleTransferOwner(deps.Chat))
					r.Get("/conversations/{id}/invite-links", handleInviteList(deps.Chat))
					r.Post("/conversations/{id}/invite-links", handleInviteCreate(deps.Chat))
					r.Delete("/conversations/{id}/invite-links/{inviteId}", handleInviteRevoke(deps.Chat))
					r.Get("/conversations/{id}/join-requests", handleJoinRequests(deps.Chat))
					r.Post("/conversations/{id}/join-requests/{userId}/approve", handleJoinResolve(deps.Chat, true))
					r.Post("/conversations/{id}/join-requests/{userId}/reject", handleJoinResolve(deps.Chat, false))
					r.Post("/conversations/{id}/members/{userId}", handleGroupMember(deps.Chat, true))
					r.Delete("/conversations/{id}/members/{userId}", handleGroupMember(deps.Chat, false))
					r.Post("/conversations/{id}/members/{userId}/role", handleSetMemberRole(deps.Chat))
					r.Get("/conversations/{id}/messages", handleListMessages(deps.Chat))
					r.Post("/conversations/{id}/messages", handleSendMessage(deps.Chat))
					r.Post("/conversations/{id}/polls", handleCreatePoll(deps.Chat))
					r.Get("/conversations/{id}/members", handleListMembers(deps.Chat))
					r.Post("/conversations/{id}/read", handleRead(deps.Chat))
					r.Post("/conversations/{id}/unread", handleMarkUnread(deps.Chat))
					r.Post("/joins", handleInviteJoin(deps.Chat))
					r.Post("/messages/{messageId}/vote", handleVotePoll(deps.Chat))
					if deps.MediumImpact != nil {
						r.Patch("/messages/{messageId}", handleEditWithHistory(deps.MediumImpact))
						r.Get("/messages/{messageId}/info", handleMessageInfo(deps.MediumImpact))
						r.Get("/messages/{messageId}/edits", handleEditHistory(deps.MediumImpact))
					} else {
						r.Patch("/messages/{messageId}", handleEditMessage(deps.Chat))
					}
					r.Delete("/messages/{messageId}", handleDeleteMessage(deps.Chat))
					r.Post("/messages/{messageId}/delivered", handleDelivered(deps.Chat))
					r.Post("/messages/{messageId}/reactions", handleReact(deps.Chat))
					r.Post("/messages/{messageId}/star", handleStar(deps.Chat))
					r.Post("/messages/forward", handleForward(deps.Chat))
					r.Get("/messages/starred", handleListStarred(deps.Chat))
					r.Get("/search/messages", handleSearchMessages(deps.Chat))
					r.Get("/users/{userId}/presence", handlePresence(deps.Chat))
					r.Post("/sync", handleSync(deps.Chat))
					if deps.Tickets != nil {
						r.Post("/ws/ticket", handleIssueWSTicket(deps.Tickets))
					}
				}
				if deps.Media != nil {
					r.Post("/media/upload-url", handleMediaCreate(deps.Media))
					r.Put("/media/{id}/upload", handleMediaUpload(deps.Media))
					r.Post("/media/{id}/complete", handleMediaComplete(deps.Media))
					r.Get("/media/{id}", handleMediaGet(deps.Media))
					r.Get("/media/{id}/download", handleMediaDownload(deps.Media))
				}
				if deps.LinkPreview != nil {
					r.Post("/link-previews", handleLinkPreview(deps.LinkPreview))
				}
				if deps.Push != nil {
					r.Post("/push/tokens", handlePushRegister(deps.Push))
					r.Delete("/push/tokens", handlePushUnregister(deps.Push))
				}
				if deps.E2EE != nil {
					r.Put("/devices/me/keys", handleE2EEBundlePut(deps.E2EE))
					r.Post("/devices/me/prekeys", handleE2EEPrekeys(deps.E2EE))
					r.Get("/users/{userId}/key-bundle", handleE2EEUserBundle(deps.E2EE))
					r.Get("/users/{userId}/key-bundles", handleE2EEBundlesList(deps.E2EE))
					r.Get("/users/{userId}/key-bundles/encrypt", handleE2EEBundlesEncrypt(deps.E2EE))
					r.Post("/safety-numbers/ack", handleSafetyAck(deps.E2EE))
					r.Post("/conversations/{id}/e2ee", handleConversationE2EE(deps.E2EE))
					r.Get("/backups", handleBackupList(deps.E2EE))
					r.Get("/backups/latest", handleBackupLatest(deps.E2EE))
					r.Post("/backups", handleBackupCreate(deps.E2EE))
					r.Put("/backups/{id}/upload", handleBackupUpload(deps.E2EE))
					r.Get("/backups/{id}/download", handleBackupDownload(deps.E2EE))
				}
				if deps.StatusCall != nil {
					r.Get("/status", handleStatusFeed(deps.StatusCall))
					r.Post("/status", handleStatusPost(deps.StatusCall))
					r.Post("/status/{id}/view", handleStatusView(deps.StatusCall))
					r.Get("/calls", handleListCalls(deps.StatusCall))
					r.Post("/calls", handleCallStart(deps.StatusCall))
					r.Post("/calls/{id}", handleCallUpdate(deps.StatusCall))
					r.Post("/calls/{id}/ice", handleCallICE(deps.StatusCall))
					r.Post("/conversations/{id}/disappearing", handleDisappearing(deps.StatusCall))
				}
				if deps.Safety != nil {
					r.Post("/reports", handleReport(deps.Safety))
					r.Get("/account/export", handleAccountExport(deps.Safety))
				}
				if deps.Communities != nil {
					r.Get("/communities", handleCommunityList(deps.Communities))
					r.Post("/communities", handleCommunityCreate(deps.Communities))
					r.Get("/communities/{id}", handleCommunityGet(deps.Communities))
					r.Patch("/communities/{id}", handleCommunityUpdate(deps.Communities))
					r.Post("/communities/{id}/members", handleCommunityAddMember(deps.Communities))
					r.Delete("/communities/{id}/members/{userId}", handleCommunityRemoveMember(deps.Communities))
					r.Post("/communities/{id}/groups", handleCommunityLinkGroup(deps.Communities))
					r.Delete("/communities/{id}/groups/{conversationId}", handleCommunityUnlinkGroup(deps.Communities))
				}
				if deps.Stickers != nil {
					r.Get("/stickers/packs", handleStickerPacks(deps.Stickers))
					r.Get("/stickers/packs/{id}", handleStickerPack(deps.Stickers))
					r.Get("/gifs/search", handleGIFSearch(deps.Stickers))
				}
				if deps.Channels != nil {
					r.Get("/channels", handleChannelDiscover(deps.Channels))
					r.Get("/channels/following", handleChannelFollowing(deps.Channels))
					r.Post("/channels", handleChannelCreate(deps.Channels))
					r.Get("/channels/{id}", handleChannelGet(deps.Channels))
					r.Post("/channels/{id}/follow", handleChannelFollow(deps.Channels, true))
					r.Delete("/channels/{id}/follow", handleChannelFollow(deps.Channels, false))
					r.Get("/channels/{id}/posts", handleChannelPosts(deps.Channels))
					r.Post("/channels/{id}/posts", handleChannelPostCreate(deps.Channels))
				}
				if deps.HighImpact != nil {
					r.Get("/lists", handleLists(deps.HighImpact))
					r.Post("/lists", handleListCreate(deps.HighImpact))
					r.Get("/lists/{id}", handleListGet(deps.HighImpact))
					r.Delete("/lists/{id}", handleListDelete(deps.HighImpact))
					r.Get("/scheduled/messages", handleScheduledMessages(deps.HighImpact))
					r.Post("/scheduled/messages", handleScheduleMessage(deps.HighImpact))
					r.Delete("/scheduled/messages/{id}", handleCancelScheduledMessage(deps.HighImpact))
					r.Get("/scheduled/calls", handleScheduledCalls(deps.HighImpact))
					r.Post("/scheduled/calls", handleScheduleCall(deps.HighImpact))
					r.Delete("/scheduled/calls/{id}", handleCancelScheduledCall(deps.HighImpact))
					r.Post("/scheduled/flush", handleFlushScheduled(deps.HighImpact))
					r.Get("/communities/{id}/events", handleEvents(deps.HighImpact))
					r.Post("/communities/{id}/events", handleEventCreate(deps.HighImpact))
					r.Post("/communities/{id}/events/{eventId}/rsvp", handleEventRSVP(deps.HighImpact))
					r.Get("/communities/{id}/announcements", handleAnnouncements(deps.HighImpact))
					r.Post("/communities/{id}/announcements", handleAnnounce(deps.HighImpact))
					r.Post("/voice-rooms", handleVoiceRoomStart(deps.HighImpact))
					r.Get("/voice-rooms/by-conversation/{conversationId}", handleVoiceRoomGet(deps.HighImpact))
					r.Post("/voice-rooms/{id}/join", handleVoiceRoomJoin(deps.HighImpact))
					r.Post("/voice-rooms/{id}/leave", handleVoiceRoomLeave(deps.HighImpact))
					r.Post("/voice-rooms/{id}/close", handleVoiceRoomClose(deps.HighImpact))
					r.Post("/calls/group", handleGroupCallStart(deps.HighImpact))
					r.Post("/calls/link", handleCallLinkCreate(deps.HighImpact))
					r.Post("/calls/link/{token}/join", handleCallLinkJoin(deps.HighImpact))
					r.Post("/channels/posts/{postId}/reactions", handleChannelReact(deps.HighImpact))
					r.Get("/sync/companion", handleCompanionSync(deps.HighImpact))
					r.Post("/conversations/{id}/clear-media", handleClearMedia(deps.HighImpact))
					r.Post("/translate", handleTranslate())
				}
				if deps.MediumImpact != nil {
					r.Get("/conversations/{id}/theme", handleThemeGet(deps.MediumImpact))
					r.Put("/conversations/{id}/theme", handleThemeSet(deps.MediumImpact))
					r.Post("/conversations/{id}/location", handleSendLocation(deps.MediumImpact))
					r.Post("/conversations/{id}/contact", handleSendContact(deps.MediumImpact))
					r.Post("/conversations/{id}/album", handleSendAlbum(deps.MediumImpact))
					r.Get("/conversations/{id}/events", handleConvEvents(deps.MediumImpact))
					r.Post("/conversations/{id}/events", handleConvEventCreate(deps.MediumImpact))
					r.Post("/conversations/{id}/events/{eventId}/rsvp", handleConvEventRSVP(deps.MediumImpact))
					r.Get("/conversations/{id}/storage", handleConversationStorage(deps.MediumImpact))
					r.Post("/conversations/{id}/export", handleChatExport(deps.MediumImpact))
					r.Get("/exports/{exportId}", handleChatExportGet(deps.MediumImpact))
					r.Get("/broadcasts", handleBroadcasts(deps.MediumImpact))
					r.Post("/broadcasts", handleBroadcastCreate(deps.MediumImpact))
					r.Delete("/broadcasts/{id}", handleBroadcastDelete(deps.MediumImpact))
					r.Post("/broadcasts/{id}/send", handleBroadcastSend(deps.MediumImpact))
					r.Post("/calls/{id}/missed-note", handleMissedCallNote(deps.MediumImpact))
					r.Get("/calls/{id}/missed-notes", handleMissedCallNotes(deps.MediumImpact))
					r.Post("/calls/link/{token}/join-notify", handleCallLinkJoinNotify(deps.MediumImpact))
					r.Get("/stickers/mine", handleUserStickers(deps.MediumImpact))
					r.Post("/stickers/mine", handleUserStickerCreate(deps.MediumImpact))
					r.Get("/stickers/suggest", handleStickerSuggest(deps.MediumImpact))
				}
				if deps.Polish != nil {
					r.Get("/conversations/{id}/privacy", handlePrivacyGet(deps.Polish))
					r.Put("/conversations/{id}/privacy", handlePrivacySet(deps.Polish))
					r.Get("/theme-presets", handleThemePresets(deps.Polish))
					r.Post("/conversations/{id}/theme/preset", handleThemeApply(deps.Polish))
					r.Post("/transfer/create", handleTransferCreate(deps.Polish))
					r.Post("/transfer/redeem", handleTransferRedeem(deps.Polish))
					r.Get("/conversations/{id}/highlights", handleHighlights(deps.Polish))
					r.Post("/conversations/{id}/highlights", handleHighlightAdd(deps.Polish))
					r.Delete("/conversations/{id}/highlights/{highlightId}", handleHighlightRemove(deps.Polish))
					r.Get("/conversations/{id}/online", handleGroupOnline(deps.Polish))
					r.Post("/messages/{messageId}/view-once/open", handleViewOnceOpen(deps.Polish))
					r.Get("/stickers/maker", handleStickerMakerList(deps.Polish))
					r.Post("/stickers/maker", handleStickerMakerCreate(deps.Polish))
					r.Get("/messages/{messageId}/poll/voters", handlePollVoters(deps.Polish))
					r.Post("/messages/{messageId}/poll/create-group", handlePollCreateGroup(deps.Polish))
					r.Post("/calls/{id}/missed-note/rich", handleRichMissedNote(deps.Polish))
				}
			})
		})
	}

	return r
}
