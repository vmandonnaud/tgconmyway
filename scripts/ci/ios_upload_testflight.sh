#!/usr/bin/env bash
# Uploads build/ios/ipa/*.ipa to TestFlight via xcrun altool.
# Called from .gitlab/ci/ios.yml after flutter build ipa.
#
# Required env vars (all from GitLab CI variables):
#   APP_STORE_CONNECT_API_KEY_CONTENT — file-type, path to AuthKey_*.p8
#   APP_STORE_CONNECT_API_KEY_ID      — ~10-char hex key ID
#   APP_STORE_CONNECT_ISSUER_ID       — UUID issuer ID
set -euo pipefail

: "${APP_STORE_CONNECT_API_KEY_CONTENT:?file-type CI var, path to AuthKey_*.p8}"
: "${APP_STORE_CONNECT_API_KEY_ID:?~10-char key ID}"
: "${APP_STORE_CONNECT_ISSUER_ID:?UUID issuer ID}"

PRIVATE_KEYS_DIR="$HOME/.appstoreconnect/private_keys"
mkdir -p "$PRIVATE_KEYS_DIR"
cp "$APP_STORE_CONNECT_API_KEY_CONTENT" \
    "$PRIVATE_KEYS_DIR/AuthKey_${APP_STORE_CONNECT_API_KEY_ID}.p8"

IPA_PATH="$(find build/ios/ipa -name '*.ipa' -type f | head -n1)"
if [[ -z "$IPA_PATH" ]]; then
    echo "No .ipa found under build/ios/ipa" >&2
    exit 1
fi

echo "Uploading $IPA_PATH to TestFlight"
xcrun altool --upload-app \
    -f "$IPA_PATH" \
    -t ios \
    --apiKey "$APP_STORE_CONNECT_API_KEY_ID" \
    --apiIssuer "$APP_STORE_CONNECT_ISSUER_ID"
