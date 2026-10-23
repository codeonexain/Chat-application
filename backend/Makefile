.PHONY: up down tidy test test-integration run-api run-worker migrate seed lint fmt vet

up:
	docker compose up -d

down:
	docker compose down

tidy:
	go mod tidy

fmt:
	gofmt -w ./cmd ./internal

vet:
	go vet ./...

test:
	go test ./...

test-integration:
	TEST_POSTGRES_DSN=postgres://relay:relay@localhost:5432/relay?sslmode=disable go test ./internal/platform/migrate -count=1

run-api:
	go run ./cmd/api

run-worker:
	go run ./cmd/worker

migrate:
	go run ./cmd/migrate

seed:
	go run ./cmd/seed

lint: fmt vet test
