package objectstore

import (
	"bytes"
	"context"
	"testing"
)

func TestMemoryPutGet(t *testing.T) {
	m := NewMemory()
	ctx := context.Background()
	data := []byte("hello")
	if err := m.Put(ctx, "a", "text/plain", bytes.NewReader(data), int64(len(data))); err != nil {
		t.Fatal(err)
	}
	rc, ct, size, err := m.Get(ctx, "a")
	if err != nil {
		t.Fatal(err)
	}
	defer rc.Close()
	if ct != "text/plain" || size != 5 {
		t.Fatalf("got ct=%s size=%d", ct, size)
	}
}

func TestMemoryRejectsOversize(t *testing.T) {
	m := NewMemory()
	big := bytes.Repeat([]byte("x"), MaxObjectBytes+1)
	err := m.Put(context.Background(), "b", "application/octet-stream", bytes.NewReader(big), -1)
	if err == nil {
		t.Fatal("expected oversize error")
	}
}
