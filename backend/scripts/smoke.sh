#!/usr/bin/env bash
# End-to-end check against a running Axo backend.
# Usage: scripts/smoke.sh [BASE_URL] [ADMIN_EMAIL] [ADMIN_PASSWORD]
set -euo pipefail

BASE="${1:-http://127.0.0.1:8090}"
ADMIN_EMAIL="${2:-admin@axo.local}"
ADMIN_PASS="${3:-AxoAdmin12345}"
STAMP="$(date +%s)"
PARENT_EMAIL="smoke-$STAMP@axo.local"
PARENT_PASS="Smoke-$STAMP-pass"

say() { printf '\n== %s\n' "$1"; }
json() { jq -r "$1"; }

say "admin auth"
ADMIN_TOKEN=$(curl -sf -X POST "$BASE/api/collections/_superusers/auth-with-password" \
  -H 'Content-Type: application/json' \
  -d "{\"identity\":\"$ADMIN_EMAIL\",\"password\":\"$ADMIN_PASS\"}" | json .token)

say "create parent $PARENT_EMAIL"
curl -sf -X POST "$BASE/api/collections/users/records" \
  -H "Authorization: $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  -d "{\"email\":\"$PARENT_EMAIL\",\"password\":\"$PARENT_PASS\",\"passwordConfirm\":\"$PARENT_PASS\",\"name\":\"Smoke\"}" >/dev/null

PARENT_TOKEN=$(curl -sf -X POST "$BASE/api/collections/users/auth-with-password" \
  -H 'Content-Type: application/json' \
  -d "{\"identity\":\"$PARENT_EMAIL\",\"password\":\"$PARENT_PASS\"}" | json .token)

say "signup must be refused"
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/api/collections/users/records" \
  -H 'Content-Type: application/json' \
  -d '{"email":"nobody@example.com","password":"Whatever-123456","passwordConfirm":"Whatever-123456"}')
[ "$code" = "403" ] || { echo "expected 403, got $code"; exit 1; }

say "family for $PARENT_EMAIL"
FAMILY=$(curl -sf -X POST "$BASE/api/collections/families/records" \
  -H "Authorization: $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  -d "{\"name\":\"Smoke $STAMP\"}" | json .id)
curl -sf -X PATCH "$BASE/api/collections/users/records/$(curl -sf "$BASE/api/collections/users/records?filter=email='$PARENT_EMAIL'" \
  -H "Authorization: $ADMIN_TOKEN" | json '.items[0].id')" \
  -H "Authorization: $ADMIN_TOKEN" -H 'Content-Type: application/json' \
  -d "{\"family\":\"$FAMILY\"}" >/dev/null

say "a parent without a family cannot show a code"
NOFAM_EMAIL="smoke-nofam-$STAMP@axo.local"
curl -sf -X POST "$BASE/api/collections/users/records" -H "Authorization: $ADMIN_TOKEN" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"$NOFAM_EMAIL\",\"password\":\"$PARENT_PASS\",\"passwordConfirm\":\"$PARENT_PASS\"}" >/dev/null
NOFAM_TOKEN=$(curl -sf -X POST "$BASE/api/collections/users/auth-with-password" \
  -H 'Content-Type: application/json' -d "{\"identity\":\"$NOFAM_EMAIL\",\"password\":\"$PARENT_PASS\"}" | json .token)
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/api/axo/link/new" -H "Authorization: $NOFAM_TOKEN")
[ "$code" = "403" ] || { echo "expected 403 for a parent without a family, got $code"; exit 1; }

say "link code + claim"
LINK=$(curl -sf -X POST "$BASE/api/axo/link/new" -H "Authorization: $PARENT_TOKEN")
CODE=$(echo "$LINK" | json .code)
CLAIM=$(curl -sf -X POST "$BASE/api/axo/link/claim" -H 'Content-Type: application/json' \
  -d "{\"code\":\"$CODE\",\"name\":\"Smoke child\",\"platform\":\"android\",\"appVersion\":\"1.2.18\"}")
DEVICE=$(echo "$CLAIM" | json .deviceId)
DEVICE_TOKEN=$(echo "$CLAIM" | json .token)

say "re-claim must fail"
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/api/axo/link/claim" \
  -H 'Content-Type: application/json' -d "{\"code\":\"$CODE\"}")
[ "$code" = "404" ] || { echo "expected 404, got $code"; exit 1; }

say "upload fixture twice"
FIRST=$(curl -sf -X POST "$BASE/api/axo/upload" -H "Authorization: Bearer $DEVICE_TOKEN" \
  -H 'Content-Type: application/json' --data-binary @testdata/export.json)
SECOND=$(curl -sf -X POST "$BASE/api/axo/upload" -H "Authorization: Bearer $DEVICE_TOKEN" \
  -H 'Content-Type: application/json' --data-binary @testdata/export.json)
[ "$(echo "$FIRST" | json .tasks)" -gt 0 ] || { echo "first upload stored no tasks"; exit 1; }
[ "$(echo "$SECOND" | json .tasks)" = "0" ] || { echo "second upload was not idempotent"; exit 1; }

say "parent reads the child"
DEVICES=$(curl -sf "$BASE/api/collections/devices/records" -H "Authorization: $PARENT_TOKEN")
[ "$(echo "$DEVICES" | json '.items | length')" = "1" ] || { echo "expected one device"; exit 1; }
TASKS=$(curl -sf --get "$BASE/api/collections/tasks/records" \
  --data-urlencode "filter=device=\"$DEVICE\" && archived=false" -H "Authorization: $PARENT_TOKEN")
[ "$(echo "$TASKS" | json '.items | length')" = "3" ] || { echo "expected three active tasks"; exit 1; }

say "parent verifies a task, kid pulls the change"
STATUS=$(curl -sf --get "$BASE/api/collections/task_statuses/records" \
  --data-urlencode "filter=device=\"$DEVICE\" && taskId=\"read\" && day=\"2026-12-12\"" \
  -H "Authorization: $PARENT_TOKEN" | json '.items[0].id')
curl -sf -X PATCH "$BASE/api/collections/task_statuses/records/$STATUS" \
  -H "Authorization: $PARENT_TOKEN" -H 'Content-Type: application/json' \
  -d '{"status":"verified","updatedBy":"parent"}' >/dev/null
CHANGES=$(curl -sf "$BASE/api/axo/changes?since=2000-01-01T00:00:00Z" -H "Authorization: Bearer $DEVICE_TOKEN")
echo "$CHANGES" | jq -e '[.taskStatuses[] | select(.updatedBy == "parent" and .status == "verified")] | length > 0' >/dev/null \
  || { echo "changes did not include the parent verification"; exit 1; }

say "a second parent of the same family sees the device"
CO_EMAIL="smoke-co-$STAMP@axo.local"
curl -sf -X POST "$BASE/api/collections/users/records" -H "Authorization: $ADMIN_TOKEN" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"$CO_EMAIL\",\"password\":\"$PARENT_PASS\",\"passwordConfirm\":\"$PARENT_PASS\",\"family\":\"$FAMILY\"}" >/dev/null
CO_TOKEN=$(curl -sf -X POST "$BASE/api/collections/users/auth-with-password" \
  -H 'Content-Type: application/json' -d "{\"identity\":\"$CO_EMAIL\",\"password\":\"$PARENT_PASS\"}" | json .token)
COUNT=$(curl -sf "$BASE/api/collections/devices/records" -H "Authorization: $CO_TOKEN" | json '.items | length')
[ "$COUNT" = "1" ] || { echo "co-parent cannot see the shared child"; exit 1; }

say "another family cannot see the device"
OTHER_EMAIL="smoke-other-$STAMP@axo.local"
curl -sf -X POST "$BASE/api/collections/users/records" -H "Authorization: $ADMIN_TOKEN" \
  -H 'Content-Type: application/json' \
  -d "{\"email\":\"$OTHER_EMAIL\",\"password\":\"$PARENT_PASS\",\"passwordConfirm\":\"$PARENT_PASS\"}" >/dev/null
OTHER_TOKEN=$(curl -sf -X POST "$BASE/api/collections/users/auth-with-password" \
  -H 'Content-Type: application/json' -d "{\"identity\":\"$OTHER_EMAIL\",\"password\":\"$PARENT_PASS\"}" | json .token)
COUNT=$(curl -sf "$BASE/api/collections/devices/records" -H "Authorization: $OTHER_TOKEN" | json '.items | length')
[ "$COUNT" = "0" ] || { echo "device leaked to another family"; exit 1; }
code=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/api/collections/devices/records/$DEVICE" \
  -H "Authorization: $OTHER_TOKEN")
[ "$code" = "404" ] || { echo "expected 404 reading another family's device, got $code"; exit 1; }
LEAK=$(curl -sf "$BASE/api/collections/days/records?filter=device='$DEVICE'" \
  -H "Authorization: $OTHER_TOKEN" | json '.items | length')
[ "$LEAK" = "0" ] || { echo "days leaked to another family"; exit 1; }

say "parents rename the child, the kid app sees it"
# The kid app reports itself as "Axo"; the household names it from the parent app.
NAME=$(curl -sf -X PATCH "$BASE/api/collections/devices/records/$DEVICE" \
  -H "Authorization: $PARENT_TOKEN" -H 'Content-Type: application/json' \
  -d '{"name":"  Mia  "}' | json .name)
[ "$NAME" = "Mia" ] || { echo "expected the name to be trimmed to Mia, got $NAME"; exit 1; }
NAME=$(curl -sf -X PATCH "$BASE/api/collections/devices/records/$DEVICE" \
  -H "Authorization: $CO_TOKEN" -H 'Content-Type: application/json' \
  -d '{"name":"Mia K."}' | json .name)
[ "$NAME" = "Mia K." ] || { echo "the co-parent could not rename the child, got $NAME"; exit 1; }
SEEN=$(curl -sf "$BASE/api/axo/device/me" -H "Authorization: Bearer $DEVICE_TOKEN" | json .device.name)
[ "$SEEN" = "Mia K." ] || { echo "the kid app still sees '$SEEN'"; exit 1; }
code=$(curl -s -o /dev/null -w '%{http_code}' -X PATCH "$BASE/api/collections/devices/records/$DEVICE" \
  -H "Authorization: $OTHER_TOKEN" -H 'Content-Type: application/json' -d '{"name":"Hijacked"}')
[ "$code" = "404" ] || { echo "expected 404 renaming another family's child, got $code"; exit 1; }
code=$(curl -s -o /dev/null -w '%{http_code}' -X PATCH "$BASE/api/collections/devices/records/$DEVICE" \
  -H "Authorization: $PARENT_TOKEN" -H 'Content-Type: application/json' -d '{"name":"   "}')
[ "$code" = "400" ] || { echo "expected 400 for a blank name, got $code"; exit 1; }

say "OK — all smoke checks passed"
