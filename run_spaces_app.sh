#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
API_BASE_URL="${API_BASE_URL:-http://localhost:3000/api}"
HEALTH_URL="${API_BASE_URL%/}/health"
FLUTTER_DEVICE_ID="${FLUTTER_DEVICE_ID:-}"
api_pid=""
api_ready=0

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  cat <<'USAGE'
Usage: ./run_spaces_app.sh [Flutter run options]

Starts the local API if it is not already healthy, then launches the iOS app.
The first supported iOS simulator is selected by default.
Set FLUTTER_DEVICE_ID to choose a specific simulator.
Set API_BASE_URL to override the app and API health-check URL.
USAGE
  exit 0
fi

if [[ -z "$FLUTTER_DEVICE_ID" ]]; then
  FLUTTER_DEVICE_ID="$(
    flutter devices --machine |
      python3 -c '
import json
import sys

devices = json.load(sys.stdin)
device = next(
    (
        item
        for item in devices
        if item.get("isSupported") and item.get("targetPlatform") == "ios"
    ),
    None,
)
print(device["id"] if device else "")
'
  )"
  if [[ -z "$FLUTTER_DEVICE_ID" ]]; then
    printf 'No supported iOS simulator is available. Set FLUTTER_DEVICE_ID or start a simulator.\n' >&2
    exit 1
  fi
fi

cleanup() {
  if [[ -n "$api_pid" ]]; then
    kill "$api_pid" 2>/dev/null || true
    wait "$api_pid" 2>/dev/null || true
  fi
}

trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if curl -fsS --max-time 2 "$HEALTH_URL" >/dev/null 2>&1; then
  printf 'Reusing healthy API at %s\n' "$API_BASE_URL"
else
  printf 'Starting local API...\n'
  npm --prefix "$ROOT_DIR/backend" run start:dev &
  api_pid=$!

  for _ in {1..60}; do
    if curl -fsS --max-time 2 "$HEALTH_URL" >/dev/null 2>&1; then
      api_ready=1
      break
    fi
    if ! kill -0 "$api_pid" 2>/dev/null; then
      api_exit_status=0
      wait "$api_pid" || api_exit_status=$?
      printf 'The API process exited before becoming healthy (status %s).\n' \
        "$api_exit_status" >&2
      exit 1
    fi
    sleep 1
  done

  if [[ "$api_ready" -ne 1 ]]; then
    printf 'API did not become healthy at %s within 60 seconds.\n' "$HEALTH_URL" >&2
    exit 1
  fi
fi

printf 'Launching Flutter app on device: %s\n' "$FLUTTER_DEVICE_ID"
API_BASE_URL="$API_BASE_URL" \
  "$ROOT_DIR/mobile/scripts/run_ios_local.sh" \
  -d "$FLUTTER_DEVICE_ID" \
  "$@"
