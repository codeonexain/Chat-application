package service_test

import (
	"testing"

	"github.com/google/uuid"
	"github.com/relay/chat/internal/repository"
	"github.com/relay/chat/internal/service"
)

func TestStickerPackSeedAndGIFFallback(t *testing.T) {
	s := newStack(t)
	svc := service.NewStickerService(repository.NewStickerRepo(s.pool))
	packs, err := svc.ListPacks(s.ctx)
	if err != nil {
		t.Fatal(err)
	}
	if len(packs) == 0 {
		t.Fatal("expected seeded sticker pack")
	}
	pack, err := svc.GetPack(s.ctx, packs[0].ID)
	if err != nil || len(pack.Stickers) == 0 {
		t.Fatalf("pack stickers: %v %#v", err, pack)
	}
	gifs, err := svc.SearchGIFs(s.ctx, "party", 4)
	if err != nil || len(gifs) == 0 {
		t.Fatalf("gif fallback: %v %#v", err, gifs)
	}
}

func TestCommunityCreateList(t *testing.T) {
	s := newStack(t)
	u, err := s.auth.SignUp(s.ctx, "CommOwner", "comm_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{Platform: "test"})
	if err != nil {
		t.Fatal(err)
	}
	svc := service.NewCommunityService(repository.NewCommunityRepo(s.pool), s.chat)
	c, err := svc.Create(s.ctx, u.User.ID, "Builders", "lab notes")
	if err != nil {
		t.Fatal(err)
	}
	list, err := svc.List(s.ctx, u.User.ID)
	if err != nil || len(list) == 0 {
		t.Fatalf("list: %v %#v", err, list)
	}
	detail, err := svc.Get(s.ctx, u.User.ID, c.ID)
	if err != nil || detail.MyRole != "owner" {
		t.Fatalf("detail: %v %#v", err, detail)
	}
}

func TestDeviceLinkCodeRoundTrip(t *testing.T) {
	s := newStack(t)
	auth := s.auth.WithDeviceLinks(repository.NewDeviceLinkRepo(s.pool))
	u, err := auth.SignUp(s.ctx, "LinkOwner", "link_"+uuid.NewString()+"@example.com", "password123", service.DeviceInput{
		Platform: "test", DeviceName: "Phone",
	})
	if err != nil {
		t.Fatal(err)
	}
	code, err := auth.CreateDeviceLinkCode(s.ctx, u.User.ID, u.Device.ID)
	if err != nil || code.Code == "" {
		t.Fatalf("create code: %v %#v", err, code)
	}
	linked, err := auth.RedeemDeviceLink(s.ctx, code.Code, service.DeviceInput{
		Platform: "test", DeviceName: "Tablet",
	})
	if err != nil {
		t.Fatal(err)
	}
	if linked.User.ID != u.User.ID {
		t.Fatalf("expected same user, got %s", linked.User.ID)
	}
	if linked.Device.ID == u.Device.ID {
		t.Fatal("expected new device")
	}
	_, err = auth.RedeemDeviceLink(s.ctx, code.Code, service.DeviceInput{Platform: "test", DeviceName: "X"})
	if err != service.ErrUnauthorized {
		t.Fatalf("second redeem want unauthorized got %v", err)
	}
}
