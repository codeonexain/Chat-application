package service

import (
	"context"
	"encoding/json"
	"time"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/platform/queue"
	"github.com/relay/chat/internal/realtime"
	"github.com/relay/chat/internal/repository"
)

type ChatService struct {
	messages *repository.MessageRepo
	hub      *realtime.Hub
	bus      *queue.Bus
}

func NewChatService(messages *repository.MessageRepo, hub *realtime.Hub, bus *queue.Bus) *ChatService {
	return &ChatService{messages: messages, hub: hub, bus: bus}
}

type sendPayload struct {
	MessageID      string `json:"message_id"`
	ConversationID string `json:"conversation_id"`
	SenderID       string `json:"sender_id"`
}

func (s *ChatService) SendMessage(ctx context.Context, conversationID, senderID, body string, notifyUserIDs []string) (domain.Message, error) {
	msg := domain.Message{
		ID:             uuid.NewString(),
		ConversationID: conversationID,
		SenderID:       senderID,
		Body:           body,
		CreatedAt:      time.Now().UTC(),
	}
	if err := s.messages.Create(ctx, msg); err != nil {
		return domain.Message{}, err
	}

	raw, _ := json.Marshal(msg)
	_ = s.hub.SendToUsers(notifyUserIDs, realtime.Envelope{
		Type:    "message.created",
		Payload: raw,
	})

	job, _ := json.Marshal(sendPayload{
		MessageID:      msg.ID,
		ConversationID: msg.ConversationID,
		SenderID:       msg.SenderID,
	})
	_ = s.bus.Publish(queue.SubjectMessageDelivered, job)
	_ = s.bus.Publish(queue.SubjectPushNotify, job)

	return msg, nil
}

func (s *ChatService) ListMessages(ctx context.Context, conversationID string) ([]domain.Message, error) {
	return s.messages.ListByConversation(ctx, conversationID, 200)
}
