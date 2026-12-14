#!/usr/bin/env bash
# Publish the axo-backend image to the family's self-hosted registry:
#
#   registry.dleibovych.com/axo-backend
#
# The registry is only reachable from the WireGuard wg0 network, so this is
# meant to run on a host that is on the VPN (the deploy host or your machine).
#
# Usage:
#   backend/scripts/docker-push.sh              # latest + a timestamp tag
#   TAG=202612141600 backend/scripts/docker-push.sh
#   TAG=latest ... backend/scripts/docker-push.sh
#
# Prerequisites:
#   - docker with the buildx plugin
#   - docker login registry.dleibovych.com   (run once, credentials cached)
#
# The image follows backend/Dockerfile: the Go/PocketBase backend plus the
# parent app built as a static Flutter web bundle, served from one origin.
# Build context is the repository root.

set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
registry="${REGISTRY:-registry.dleibovych.com}"
image="${IMAGE:-axo-backend}"
ref="${registry}/${image}"

# Default tag scheme matches what is already on the registry: each push gets a
# UTC timestamp (YYYYMMDDHHMM) plus a moving `latest`. Set TAG to push exactly
# that one tag (e.g. TAG=latest or TAG=202612141600).
tag="${TAG:-}"

# Both architectures in one multi-arch manifest so any server can pull it.
platforms="${PLATFORMS:-linux/amd64,linux/arm64}"

# Origin compiled into the parent web bundle; Dockerfile default is the same.
AXO_SERVER="${AXO_SERVER:-https://parent.axo.dleibovych.com}"

command -v docker >/dev/null 2>&1 || { echo "error: docker not found" >&2; exit 1; }
docker buildx version >/dev/null 2>&1 || { echo "error: docker buildx plugin not available" >&2; exit 1; }

# Make sure a builder exists (first run creates and defaults one).
docker buildx inspect axo >/dev/null 2>&1 || docker buildx create --name axo --use

tags=()
if [ -n "$tag" ]; then
  tags+=("$ref:$tag")
else
  ts="$(date -u +%Y%m%d%H%M)"
  tags+=("$ref:$ts" "$ref:latest")
fi

echo "==> building + pushing ${tags[*]} ($platforms)"
echo "    AXO_SERVER=$AXO_SERVER"

pushd "$repo_root" >/dev/null
for t in "${tags[@]}"; do
  docker buildx build \
    --platform "$platforms" \
    --build-arg AXO_SERVER="$AXO_SERVER" \
    -f backend/Dockerfile \
    -t "$t" \
    --push \
    .
done
popd >/dev/null

echo "==> pushed:"
for t in "${tags[@]}"; do
  echo "    $t"
done
docker buildx imagetools inspect "${tags[0]}"
