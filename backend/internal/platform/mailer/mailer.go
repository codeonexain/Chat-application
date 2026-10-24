package mailer

import (
	"fmt"
	"log/slog"
	"net/smtp"
	"os"
	"strings"
)

// Sender delivers transactional email. Falls back to structured logs when SMTP is unset.
type Sender struct {
	logger *slog.Logger
}

func New(logger *slog.Logger) *Sender {
	return &Sender{logger: logger}
}

func (s *Sender) SendOTP(email, purpose, code string) error {
	subject := "Your Relay code"
	body := fmt.Sprintf("Your Relay %s code is %s. It expires in 10 minutes.\n", purpose, code)
	return s.send(email, subject, body)
}

func (s *Sender) send(to, subject, body string) error {
	host := strings.TrimSpace(os.Getenv("SMTP_HOST"))
	from := strings.TrimSpace(os.Getenv("SMTP_FROM"))
	if from == "" {
		from = "relay@localhost"
	}
	if host == "" {
		if s.logger != nil {
			s.logger.Info("dev mailer (SMTP unset)", "to", to, "subject", subject, "body", body)
		}
		return nil
	}
	port := strings.TrimSpace(os.Getenv("SMTP_PORT"))
	if port == "" {
		port = "587"
	}
	user := os.Getenv("SMTP_USER")
	pass := os.Getenv("SMTP_PASS")
	addr := host + ":" + port
	msg := []byte("To: " + to + "\r\n" +
		"From: " + from + "\r\n" +
		"Subject: " + subject + "\r\n" +
		"MIME-Version: 1.0\r\n" +
		"Content-Type: text/plain; charset=UTF-8\r\n" +
		"\r\n" + body + "\r\n")
	var auth smtp.Auth
	if user != "" {
		auth = smtp.PlainAuth("", user, pass, host)
	}
	return smtp.SendMail(addr, auth, from, []string{to}, msg)
}
