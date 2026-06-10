#!/usr/bin/env bash
# Imports the Apple Distribution cert + provisioning profile on the CI macOS runner.
# Called from .gitlab/ci/ios.yml as a before_script step.
#
# Required env vars (all from GitLab CI variables):
#   APPLE_DIST_CERT_P12_BASE64         — file-type, path to base64 of .p12
#   APPLE_DIST_CERT_PASSWORD           — protected+masked, cert password
#   APPLE_PROVISIONING_PROFILE_BASE64  — file-type, path to base64 of the
#       .mobileprovision.
#
# Both the .p12 and .mobileprovision contain null bytes, which GitLab
# file-type variables reject, so they are base64-encoded in GitLab and
# decoded back to real bytes here.
set -euo pipefail

: "${APPLE_DIST_CERT_P12_BASE64:?file-type CI var, path to base64-encoded .p12}"
: "${APPLE_DIST_CERT_PASSWORD:?cert password}"
: "${APPLE_PROVISIONING_PROFILE_BASE64:?file-type CI var, path to base64-encoded .mobileprovision}"

# BSD mktemp appends the random suffix AFTER the full template prefix, so a
# template like `omw-dist.XXXXXX.p12` yields `omw-dist.XXXXXX.p12.Abc12345`
# — the file ends in a random suffix, not .p12, and `security import` can't
# sniff the format and fails with "Unknown format in import." Use a temp
# directory with canonical filenames instead.
SIGN_DIR="$(mktemp -d -t omw-sign)"
P12="$SIGN_DIR/dist.p12"
PROFILE="$SIGN_DIR/app.mobileprovision"
trap 'rm -rf "$SIGN_DIR"' EXIT
base64 -d -i "$APPLE_DIST_CERT_P12_BASE64" -o "$P12"
base64 -d -i "$APPLE_PROVISIONING_PROFILE_BASE64" -o "$PROFILE"

TMP_KEYCHAIN_PASS="$(openssl rand -hex 16)"
KEYCHAIN="omw-ci.keychain-db"

# `security create-keychain` fails hard if a keychain with this name already
# exists (e.g., a prior run crashed before cleanup). Delete first so the
# script is idempotent across runs. `|| true` because delete fails when the
# keychain isn't present, which is the expected state on a fresh runner.
security delete-keychain "$KEYCHAIN" 2>/dev/null || true

security create-keychain -p "$TMP_KEYCHAIN_PASS" "$KEYCHAIN"
security set-keychain-settings -lut 3600 "$KEYCHAIN"
security unlock-keychain -p "$TMP_KEYCHAIN_PASS" "$KEYCHAIN"

# Prepend the new keychain to the user's existing keychain search list so
# codesign can find the imported identity without clobbering the developer's
# login keychain on the runner host.
existing_keychains="$(security list-keychains -d user | sed 's/[\" ]//g' | tr '\n' ' ')"
# shellcheck disable=SC2086
security list-keychains -d user -s "$KEYCHAIN" $existing_keychains

security import "$P12" \
    -f pkcs12 \
    -P "$APPLE_DIST_CERT_PASSWORD" \
    -k "$KEYCHAIN" \
    -T /usr/bin/codesign \
    -T /usr/bin/security
security set-key-partition-list \
    -S apple-tool:,apple: \
    -s \
    -k "$TMP_KEYCHAIN_PASS" \
    "$KEYCHAIN"

PROFILE_DIR="$HOME/Library/MobileDevice/Provisioning Profiles"
mkdir -p "$PROFILE_DIR"
cp "$PROFILE" "$PROFILE_DIR/"

echo "iOS signing material prepared: keychain=$KEYCHAIN"
security find-identity -v -p codesigning "$KEYCHAIN"
