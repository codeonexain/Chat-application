package service

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"net"
	"net/http"
	"net/url"
	"regexp"
	"strings"
	"time"

	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/repository"
)

type LinkPreviewService struct {
	repo   *repository.LinkPreviewRepo
	client *http.Client
}

func NewLinkPreviewService(repo *repository.LinkPreviewRepo) *LinkPreviewService {
	return &LinkPreviewService{
		repo: repo,
		client: &http.Client{
			Timeout: 5 * time.Second,
			CheckRedirect: func(req *http.Request, via []*http.Request) error {
				if len(via) >= 3 {
					return http.ErrUseLastResponse
				}
				if err := assertPublicURL(req.URL); err != nil {
					return err
				}
				return nil
			},
		},
	}
}

func (s *LinkPreviewService) Fetch(ctx context.Context, rawURL string) (domain.LinkPreview, error) {
	u, err := url.Parse(strings.TrimSpace(rawURL))
	if err != nil || u.Scheme == "" || u.Host == "" {
		return domain.LinkPreview{}, ErrValidation
	}
	if u.Scheme != "http" && u.Scheme != "https" {
		return domain.LinkPreview{}, ErrValidation
	}
	if err := assertPublicURL(u); err != nil {
		return domain.LinkPreview{}, ErrValidation
	}
	hash := hashURL(u.String())
	if cached, err := s.repo.ByURLHash(ctx, hash); err == nil {
		if cached.ExpiresAt.After(time.Now().UTC()) {
			return cached, nil
		}
	}

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u.String(), nil)
	if err != nil {
		return domain.LinkPreview{}, ErrValidation
	}
	req.Header.Set("User-Agent", "RelayLinkPreview/1.0")
	res, err := s.client.Do(req)
	if err != nil {
		p := blockedPreview(hash, u.String(), "failed")
		return s.repo.Upsert(ctx, p)
	}
	defer res.Body.Close()
	if res.StatusCode >= 400 {
		p := blockedPreview(hash, u.String(), "failed")
		return s.repo.Upsert(ctx, p)
	}
	body, err := io.ReadAll(io.LimitReader(res.Body, 512*1024))
	if err != nil {
		p := blockedPreview(hash, u.String(), "failed")
		return s.repo.Upsert(ctx, p)
	}
	title, desc, image := parseOG(string(body))
	now := time.Now().UTC()
	p := domain.LinkPreview{
		URLHash:      hash,
		CanonicalURL: u.String(),
		Title:        truncate(title, 200),
		Description:  truncate(desc, 500),
		ImageURL:     truncate(image, 1000),
		Status:       "ok",
		FetchedAt:    now,
		ExpiresAt:    now.Add(s.repo.FreshTTL()),
	}
	return s.repo.Upsert(ctx, p)
}

func (s *LinkPreviewService) ByID(ctx context.Context, id string) (domain.LinkPreview, error) {
	p, err := s.repo.ByID(ctx, id)
	if err != nil {
		return domain.LinkPreview{}, ErrNotFound
	}
	return p, nil
}

func blockedPreview(hash, canonical, status string) domain.LinkPreview {
	now := time.Now().UTC()
	return domain.LinkPreview{
		URLHash: hash, CanonicalURL: canonical, Status: status,
		FetchedAt: now, ExpiresAt: now.Add(time.Hour),
	}
}

func hashURL(s string) string {
	sum := sha256.Sum256([]byte(s))
	return hex.EncodeToString(sum[:])
}

func assertPublicURL(u *url.URL) error {
	host := u.Hostname()
	if host == "" || strings.EqualFold(host, "localhost") {
		return ErrValidation
	}
	if ip := net.ParseIP(host); ip != nil {
		if !isPublicIP(ip) {
			return ErrValidation
		}
		return nil
	}
	ips, err := net.LookupIP(host)
	if err != nil {
		return ErrValidation
	}
	for _, ip := range ips {
		if !isPublicIP(ip) {
			return ErrValidation
		}
	}
	return nil
}

func isPublicIP(ip net.IP) bool {
	if ip == nil {
		return false
	}
	if ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast() ||
		ip.IsLinkLocalMulticast() || ip.IsMulticast() || ip.IsUnspecified() {
		return false
	}
	if ip.Equal(net.ParseIP("169.254.169.254")) {
		return false
	}
	return true
}

var (
	ogTitle   = regexp.MustCompile(`(?i)<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']`)
	ogDesc    = regexp.MustCompile(`(?i)<meta[^>]+property=["']og:description["'][^>]+content=["']([^"']+)["']`)
	ogImage   = regexp.MustCompile(`(?i)<meta[^>]+property=["']og:image["'][^>]+content=["']([^"']+)["']`)
	htmlTitle = regexp.MustCompile(`(?i)<title[^>]*>([^<]+)</title>`)
)

func parseOG(html string) (title, desc, image string) {
	if m := ogTitle.FindStringSubmatch(html); len(m) > 1 {
		title = m[1]
	} else if m := htmlTitle.FindStringSubmatch(html); len(m) > 1 {
		title = strings.TrimSpace(m[1])
	}
	if m := ogDesc.FindStringSubmatch(html); len(m) > 1 {
		desc = m[1]
	}
	if m := ogImage.FindStringSubmatch(html); len(m) > 1 {
		image = m[1]
	}
	return title, desc, image
}

func truncate(s string, n int) string {
	s = strings.TrimSpace(s)
	if len(s) <= n {
		return s
	}
	return s[:n]
}
