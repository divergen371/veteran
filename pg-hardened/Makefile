SERVICE ?= db
.PHONY: build up test scan
build:
	./scripts/secrets.sh
	docker compose build --pull --no-cache $(SERVICE)
up: build
	docker compose up -d --wait --no-build $(SERVICE)
test:
	./scripts/test.sh $(SERVICE)
scan:
	trivy image --format json --output scan.json --pkg-types os "$$(docker inspect --format '{{.Image}}' "$$(docker compose ps -q $(SERVICE))")"
.PHONY: archive
archive:
	TEST_IMAGE_TAG=local/pg-hardened:$(SERVICE) ./scripts/test.sh $(SERVICE)
	docker save -o pg-hardened-$(SERVICE).tar local/pg-hardened:$(SERVICE)
