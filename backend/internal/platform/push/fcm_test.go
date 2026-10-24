package push

import (
	"context"
	"errors"
	"net/http"
	"net/http/httptest"
	"testing"

	"golang.org/x/oauth2"
)

type staticToken struct{ tok string }

func (s staticToken) Token() (*oauth2.Token, error) {
	return &oauth2.Token{AccessToken: s.tok}, nil
}

func TestFCMInvalidToken(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNotFound)
		_, _ = w.Write([]byte(`{"error":{"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}`))
	}))
	defer srv.Close()

	// Point FCM at our server by hijacking ProjectID URL — FCMSender builds google URL.
	// Use a custom sender that posts to srv via HTTP client transport rewrite.
	s := FCMSender{
		ProjectID: "test",
		TokenSrc:  staticToken{tok: "x"},
		HTTP: &http.Client{
			Transport: roundTripFunc(func(req *http.Request) (*http.Response, error) {
				req.URL.Scheme = "http"
				req.URL.Host = srv.Listener.Addr().String()
				req.URL.Path = "/"
				return http.DefaultTransport.RoundTrip(req)
			}),
		},
	}
	err := s.Send(context.Background(), Token{Token: "dead", Provider: "fcm"}, Job{Body: "New message", Title: "Relay"})
	if !errors.Is(err, ErrInvalidToken) {
		t.Fatalf("want ErrInvalidToken got %v", err)
	}
}

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func TestLogSenderE2EESafeBody(t *testing.T) {
	err := LogSender{}.Send(context.Background(), Token{Provider: "fcm"}, Job{
		Title: "Relay",
		Body:  "New message",
	})
	if err != nil {
		t.Fatal(err)
	}
}
