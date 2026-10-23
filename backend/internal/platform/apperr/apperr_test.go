package apperr

import (
	"errors"
	"testing"
)

func TestAs(t *testing.T) {
	err := BadRequest("nope")
	got, ok := As(err)
	if !ok || got.Code != CodeBadRequest {
		t.Fatalf("As failed: %#v", got)
	}
	if _, ok := As(errors.New("x")); ok {
		t.Fatal("unexpected")
	}
}
