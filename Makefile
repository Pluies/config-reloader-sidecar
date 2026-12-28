build-image:
	docker buildx build --platform linux/amd64,linux/arm64 -t config-reloader-sidecar:latest .

test-e2e:
	./test/e2e.sh

.PHONY: build-image test-e2e
