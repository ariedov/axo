# Build stage: a static binary, no cgo (modernc.org/sqlite is pure Go).
FROM golang:1.27-alpine AS build

WORKDIR /src

COPY go.mod go.sum ./
RUN go mod download

COPY . .
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/axo-backend .

# Runtime stage.
FROM alpine:3.22

RUN apk add --no-cache ca-certificates tzdata \
 && addgroup -g 10001 axo \
 && adduser -u 10001 -G axo -D -H axo \
 && mkdir -p /pb_data \
 && chown axo:axo /pb_data

COPY --from=build /out/axo-backend /usr/local/bin/axo-backend

# PocketBase keeps its SQLite database, uploads and settings here.
VOLUME /pb_data

USER axo

# PocketBase resolves its default data dir (./pb_data) against the working
# directory, so running from / puts every command — serve, superuser,
# parent:create — on the /pb_data volume without extra flags.
WORKDIR /

ENV AXO_PUBLIC_URL=https://parent.axo.dleibovych.com

EXPOSE 8091

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8091/api/health || exit 1

ENTRYPOINT ["axo-backend"]
CMD ["serve", "--http=0.0.0.0:8091"]
