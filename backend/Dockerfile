# Image for parent.axo.dleibovych.com: the Go/PocketBase backend plus the parent
# app built as a static Flutter web bundle, which the server hands out from /.
# Build context is the repository root (see docker-compose.yml).

# ---------------------------------------------------------------------------
# 1. The parent app as a web build.
# ---------------------------------------------------------------------------
FROM debian:bookworm-slim AS web

# Pinned so an image rebuild does not silently pick up a new Flutter.
ARG FLUTTER_VERSION=3.50.3
ARG FLUTTER_SHA256=2e33e549e2dc61593bad95296ca55da2bae072c2d84e9c010d80a982037364ce

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl git unzip xz-utils libstdc++6 \
 && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL -o /tmp/flutter.tar.xz \
      "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
 && echo "${FLUTTER_SHA256}  /tmp/flutter.tar.xz" | sha256sum -c - \
 && mkdir -p /opt \
 && tar -xJf /tmp/flutter.tar.xz -C /opt \
 && rm /tmp/flutter.tar.xz \
 && git config --global --add safe.directory /opt/flutter

ENV PATH="/opt/flutter/bin:${PATH}"

WORKDIR /src/parent

# Packages first: a source-only change then skips the SDK dependency resolve.
COPY parent/pubspec.yaml parent/pubspec.lock ./
RUN flutter pub get

COPY parent/ ./

# The origin the app calls. It is served by this same server, so the default is
# the public host; --build-arg AXO_SERVER=... points a test image elsewhere.
ARG AXO_SERVER=https://parent.axo.dleibovych.com

# --no-web-resources-cdn keeps CanvasKit and friends in the bundle instead of
# loading them from gstatic.com, so the app works without third-party origins.
RUN flutter build web --release \
      --no-web-resources-cdn \
      --dart-define=AXO_SERVER="${AXO_SERVER}" \
 && test -f build/web/index.html

# ---------------------------------------------------------------------------
# 2. The backend: a static binary, no cgo (modernc.org/sqlite is pure Go).
# ---------------------------------------------------------------------------
FROM golang:1.27-alpine AS build

WORKDIR /src

COPY backend/go.mod backend/go.sum ./
RUN go mod download

COPY backend/ ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/axo-backend .

# ---------------------------------------------------------------------------
# 3. Runtime: backend + web bundle on one origin.
# ---------------------------------------------------------------------------
FROM alpine:3.22

RUN apk add --no-cache ca-certificates tzdata \
 && addgroup -g 10001 axo \
 && adduser -u 10001 -G axo -D -H axo \
 && mkdir -p /pb_data \
 && chown axo:axo /pb_data

COPY --from=build /out/axo-backend /usr/local/bin/axo-backend

# The parent app's web build, served at / by the backend.
COPY --from=web /src/parent/build/web /pb_public

# PocketBase keeps its SQLite database, uploads and settings here.
VOLUME /pb_data

USER axo

# PocketBase resolves its default data dir (./pb_data) and the web bundle
# (AXO_PUBLIC_DIR) against the working directory, so running from / puts
# everything where the image expects it without extra flags.
WORKDIR /

ENV AXO_PUBLIC_DIR=/pb_public \
    AXO_PUBLIC_URL=https://parent.axo.dleibovych.com

EXPOSE 8091

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -q --spider http://127.0.0.1:8091/api/health || exit 1

ENTRYPOINT ["axo-backend"]
CMD ["serve", "--http=0.0.0.0:8091"]
