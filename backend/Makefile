.PHONY: up down run-api run-worker migrate tidy

up:
	docker compose up -d

down:
	docker compose down

tidy:
	go mod tidy

run-api:
	go run ./cmd/api

run-worker:
	go run ./cmd/worker

migrate:
	go run ./cmd/migrate
