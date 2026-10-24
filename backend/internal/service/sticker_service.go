package service

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"

	"github.com/relay/chat/internal/domain"
	"github.com/relay/chat/internal/repository"
)

type StickerService struct {
	repo   *repository.StickerRepo
	client *http.Client
}

func NewStickerService(repo *repository.StickerRepo) *StickerService {
	return &StickerService{
		repo: repo,
		client: &http.Client{Timeout: 8 * time.Second},
	}
}

func (s *StickerService) ListPacks(ctx context.Context) ([]domain.StickerPack, error) {
	return s.repo.ListPacks(ctx)
}

func (s *StickerService) GetPack(ctx context.Context, id string) (domain.StickerPack, error) {
	p, err := s.repo.PackWithStickers(ctx, id)
	if err != nil {
		return domain.StickerPack{}, ErrNotFound
	}
	return p, nil
}

func (s *StickerService) ResolveSticker(ctx context.Context, id string) (domain.Sticker, error) {
	st, err := s.repo.StickerByID(ctx, id)
	if err != nil {
		return domain.Sticker{}, ErrNotFound
	}
	return st, nil
}

func (s *StickerService) SearchGIFs(ctx context.Context, query string, limit int) ([]domain.GIFResult, error) {
	query = strings.TrimSpace(query)
	if limit <= 0 || limit > 25 {
		limit = 12
	}
	key := strings.TrimSpace(os.Getenv("TENOR_API_KEY"))
	if key == "" {
		return curatedGIFs(query, limit), nil
	}
	u := fmt.Sprintf(
		"https://tenor.googleapis.com/v2/search?q=%s&key=%s&limit=%d&media_filter=gif,tinygif",
		url.QueryEscape(query), url.QueryEscape(key), limit,
	)
	if query == "" {
		u = fmt.Sprintf(
			"https://tenor.googleapis.com/v2/featured?key=%s&limit=%d&media_filter=gif,tinygif",
			url.QueryEscape(key), limit,
		)
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, u, nil)
	if err != nil {
		return curatedGIFs(query, limit), nil
	}
	resp, err := s.client.Do(req)
	if err != nil || resp.StatusCode >= 300 {
		if resp != nil {
			_ = resp.Body.Close()
		}
		return curatedGIFs(query, limit), nil
	}
	defer resp.Body.Close()
	body, err := io.ReadAll(io.LimitReader(resp.Body, 1<<20))
	if err != nil {
		return curatedGIFs(query, limit), nil
	}
	var parsed struct {
		Results []struct {
			ID    string `json:"id"`
			Title string `json:"title"`
			Media map[string]struct {
				URL string `json:"url"`
				Dims []int `json:"dims"`
			} `json:"media_formats"`
		} `json:"results"`
	}
	if err := json.Unmarshal(body, &parsed); err != nil {
		return curatedGIFs(query, limit), nil
	}
	out := make([]domain.GIFResult, 0, len(parsed.Results))
	for _, r := range parsed.Results {
		preview := r.Media["tinygif"].URL
		full := r.Media["gif"].URL
		if full == "" {
			full = preview
		}
		if preview == "" {
			preview = full
		}
		if full == "" {
			continue
		}
		g := domain.GIFResult{ID: r.ID, Title: r.Title, PreviewURL: preview, URL: full}
		if dims := r.Media["gif"].Dims; len(dims) >= 2 {
			g.Width, g.Height = dims[0], dims[1]
		}
		out = append(out, g)
	}
	if len(out) == 0 {
		return curatedGIFs(query, limit), nil
	}
	return out, nil
}

func curatedGIFs(query string, limit int) []domain.GIFResult {
	// Public-domain / openly hosted sample GIFs for offline / no-key mode.
	all := []domain.GIFResult{
		{ID: "curated-wave", Title: "Wave", PreviewURL: "https://media.giphy.com/media/3oEjI6SIIHBdRxXI40/200.gif", URL: "https://media.giphy.com/media/3oEjI6SIIHBdRxXI40/giphy.gif"},
		{ID: "curated-thumb", Title: "Thumbs up", PreviewURL: "https://media.giphy.com/media/111ebonMs90YLu/200.gif", URL: "https://media.giphy.com/media/111ebonMs90YLu/giphy.gif"},
		{ID: "curated-party", Title: "Party", PreviewURL: "https://media.giphy.com/media/l0MYt5jPR6QX5pnqM/200.gif", URL: "https://media.giphy.com/media/l0MYt5jPR6QX5pnqM/giphy.gif"},
		{ID: "curated-clap", Title: "Clap", PreviewURL: "https://media.giphy.com/media/7rj2ZgrrXgt1m/200.gif", URL: "https://media.giphy.com/media/7rj2ZgrrXgt1m/giphy.gif"},
		{ID: "curated-lol", Title: "LOL", PreviewURL: "https://media.giphy.com/media/10JhviFuU2gWD6/200.gif", URL: "https://media.giphy.com/media/10JhviFuU2gWD6/giphy.gif"},
		{ID: "curated-ok", Title: "OK", PreviewURL: "https://media.giphy.com/media/3o7abKhOpu0NwenH3O/200.gif", URL: "https://media.giphy.com/media/3o7abKhOpu0NwenH3O/giphy.gif"},
	}
	q := strings.ToLower(query)
	out := make([]domain.GIFResult, 0, limit)
	for _, g := range all {
		if q == "" || strings.Contains(strings.ToLower(g.Title), q) || strings.Contains(g.ID, q) {
			out = append(out, g)
			if len(out) >= limit {
				break
			}
		}
	}
	if len(out) == 0 {
		if limit > len(all) {
			limit = len(all)
		}
		return all[:limit]
	}
	return out
}
