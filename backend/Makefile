BINARY := axo-backend

.PHONY: build test fmt vet smoke clean

build:
	go build -o $(BINARY) .

test:
	go test ./...

fmt:
	gofmt -w .

vet:
	go vet ./...

smoke:
	./scripts/smoke.sh

clean:
	rm -f $(BINARY)
