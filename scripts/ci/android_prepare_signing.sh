#!/usr/bin/env bash
# Materializes Android signing material + Play Integrity API key for CI.
# Called from .gitlab/ci/android.yml as a before_script step.
#
# Required env vars (all from GitLab CI variables):
#   ANDROID_KEYSTORE_FILE      — file-type, path to upload.keystore
#   ANDROID_KEYSTORE_PASSWORD  — protected+masked, keystore password
#   ANDROID_KEY_PASSWORD       — protected+masked, per-key password
#   ANDROID_KEY_ALIAS          — protected, key alias (usually 'upload')
#   PLAY_INTEGRITY_API_KEY     — protected+masked, Play Integrity API key
set -euo pipefail

: "${ANDROID_KEYSTORE_FILE:?file-type CI var, path to upload.keystore}"
: "${ANDROID_KEYSTORE_PASSWORD:?keystore password}"
: "${ANDROID_KEY_PASSWORD:?key password}"
: "${ANDROID_KEY_ALIAS:?key alias (usually 'upload')}"
: "${PLAY_INTEGRITY_API_KEY:?Play Integrity API key}"

# Reject Play Integrity API keys containing XML-special characters — they would
# produce an invalid strings.xml. API keys are alphanumeric in practice.
case "$PLAY_INTEGRITY_API_KEY" in
    *[\<\>\&]*)
        echo "PLAY_INTEGRITY_API_KEY contains XML-special characters" >&2
        exit 1
        ;;
esac

cp "$ANDROID_KEYSTORE_FILE" android/upload.keystore

cat > android/key.properties <<EOF
storePassword=$ANDROID_KEYSTORE_PASSWORD
keyPassword=$ANDROID_KEY_PASSWORD
keyAlias=$ANDROID_KEY_ALIAS
storeFile=../upload.keystore
EOF

mkdir -p android/app/src/main/res/values
cat > android/app/src/main/res/values/strings.xml <<EOF
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="play_integrity_api_key">$PLAY_INTEGRITY_API_KEY</string>
</resources>
EOF

echo "Android signing material prepared."
