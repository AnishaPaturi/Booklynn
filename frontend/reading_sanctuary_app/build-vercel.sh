#!/usr/bin/env bash
set -euo pipefail

# Release builds share the Flutter production default with Android and iOS.
# Use a dedicated override for Vercel previews or alternate deployments.
api_args=()
if [[ -n "${BOOKLYNN_API_BASE_URL:-}" ]]; then
  if [[ ! "$BOOKLYNN_API_BASE_URL" =~ ^https://[^[:space:]]+$ ]]; then
    echo "BOOKLYNN_API_BASE_URL must be a public HTTPS URL." >&2
    exit 1
  fi
  api_args+=(--dart-define="API_BASE_URL=$BOOKLYNN_API_BASE_URL")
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
flutter build web --release --no-wasm-dry-run "${api_args[@]}"
