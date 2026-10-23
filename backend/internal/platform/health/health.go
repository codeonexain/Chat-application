package health

import (
	"context"
	"sync/atomic"
	"time"
)

type Checker func(ctx context.Context) error

type Status struct {
	Status string            `json:"status"`
	Checks map[string]string `json:"checks,omitempty"`
}

// Registry tracks dependency health for readiness.
type Registry struct {
	checks   map[string]Checker
	timeout  time.Duration
	draining atomic.Bool
}

func NewRegistry(timeout time.Duration) *Registry {
	return &Registry{
		checks:  make(map[string]Checker),
		timeout: timeout,
	}
}

func (r *Registry) Register(name string, c Checker) {
	r.checks[name] = c
}

func (r *Registry) SetDraining(v bool) { r.draining.Store(v) }
func (r *Registry) Draining() bool     { return r.draining.Load() }

func (r *Registry) Live() Status {
	return Status{Status: "ok"}
}

func (r *Registry) Ready(ctx context.Context) (Status, bool) {
	if r.Draining() {
		return Status{Status: "draining"}, false
	}
	out := Status{Status: "ok", Checks: map[string]string{}}
	ok := true
	for name, check := range r.checks {
		cctx, cancel := context.WithTimeout(ctx, r.timeout)
		err := check(cctx)
		cancel()
		if err != nil {
			ok = false
			out.Status = "not_ready"
			out.Checks[name] = "fail"
		} else {
			out.Checks[name] = "ok"
		}
	}
	return out, ok
}
