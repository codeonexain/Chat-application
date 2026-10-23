package health

import (
	"context"
	"errors"
	"testing"
	"time"
)

func TestReadyFailsWhenCheckFails(t *testing.T) {
	r := NewRegistry(time.Second)
	r.Register("db", func(ctx context.Context) error { return errors.New("down") })
	status, ok := r.Ready(context.Background())
	if ok {
		t.Fatal("expected not ready")
	}
	if status.Checks["db"] != "fail" {
		t.Fatalf("checks %#v", status.Checks)
	}
}

func TestReadyOK(t *testing.T) {
	r := NewRegistry(time.Second)
	r.Register("db", func(ctx context.Context) error { return nil })
	_, ok := r.Ready(context.Background())
	if !ok {
		t.Fatal("expected ready")
	}
}
