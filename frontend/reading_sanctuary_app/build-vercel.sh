#!/usr/bin/env bash
set -euo pipefail

: "${API_BASE_URL:?Set API_BASE_URL to the Booklynn API HTTPS URL}"
if [[ ! "$API_BASE_URL" =~ ^https://[^[:space:]]+$ ]]; then
  echo "API_BASE_URL must be a public HTTPS URL." >&2
  exit 1
fi
if [[ -e .env ]]; then
  echo "Build from a clean checkout so the local .env is never bundled." >&2
  exit 1
fi

flutter_dir="$PWD/.vercel/cache/flutter"
flutter_version=3.47.6
if [[ ! -x "$flutter_dir/bin/flutter" ]]; then
  mkdir -p "$(dirname "$flutter_dir")"
  git clone --depth 1 --branch "$flutter_version" https://github.com/flutter/flutter.git "$flutter_dir"
fi
export PATH="$flutter_dir/bin:$PATH"

# Only OAuth client IDs belong in the public Flutter asset bundle.
printf 'GOOGLE_WEB_CLIENT_ID=%s\nGOOGLE_SERVER_CLIENT_ID=%s\n' \
  "${GOOGLE_WEB_CLIENT_ID:-}" "${GOOGLE_SERVER_CLIENT_ID:-}" > .env
trap 'rm -f .env' EXIT

flutter pub get
flutter build web --release --no-wasm-dry-run --dart-define="API_BASE_URL=$API_BASE_URL"
