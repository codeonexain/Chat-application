package main

import (
	"context"
	"fmt"
	"net/http"
	"time"

	"github.com/relay/chat/internal/config"
)

func pingMinio(ctx context.Context, cfg config.Config) error {
	scheme := "http"
	if cfg.MinioUseSSL {
		scheme = "https"
	}
	url := fmt.Sprintf("%s://%s/minio/health/live", scheme, cfg.MinioEndpoint)
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return err
	}
	client := &http.Client{Timeout: 2 * time.Second}
	res, err := client.Do(req)
	if err != nil {
		return err
	}
	defer res.Body.Close()
	if res.StatusCode >= 300 {
		return fmt.Errorf("minio health status %d", res.StatusCode)
	}
	return nil
}
