#!/usr/bin/env bash
# Produce a signed build/ios/ipa/Runner.ipa for App Store / TestFlight upload.
#
# Xcode 26 + macOS 26 ship openrsync as /usr/bin/rsync. Xcode's
# IDEDistributionCreateIPAStep calls it with flags (-8aPhhE + --link-dest)
# that openrsync rejects on the wire, so `flutter build ipa`'s export step
# fails with `exportArchive Copy failed`. The archive phase itself succeeds
# and produces a correctly-signed Runner.app; we package that directly into
# a .ipa, bypassing the broken export step.
#
# The fallback only triggers when the known rsync signature is present in
# the Flutter log. Any other failure re-raises, so legitimate compilation
# or signing errors still surface.
#
# Usage: scripts/ios_package_ipa.sh [BUILD_NUMBER]
#   BUILD_NUMBER defaults to 1 for local builds; CI passes $CI_PIPELINE_IID.

set -euo pipefail

BUILD_NUMBER="${1:-1}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE_PATH="$ROOT/build/ios/archive/Runner.xcarchive"
IPA_DIR="$ROOT/build/ios/ipa"
IPA_PATH="$IPA_DIR/Runner.ipa"
EXPORT_OPTIONS="$ROOT/ios/ExportOptions.plist"
LOG="$(mktemp -t ios-package.XXXXXX.log)"

if [[ ! -f "$EXPORT_OPTIONS" ]]; then
    echo "error: missing $EXPORT_OPTIONS — required to pin manual signing." >&2
    exit 1
fi

if command -v fvm >/dev/null 2>&1; then
    FLUTTER=(fvm flutter)
else
    FLUTTER=(flutter)
fi

cd "$ROOT"

echo "==> ${FLUTTER[*]} build ipa --release --build-number=$BUILD_NUMBER"
set +e
"${FLUTTER[@]}" build ipa --release \
    --build-number="$BUILD_NUMBER" \
    --export-options-plist="$EXPORT_OPTIONS" \
    2>&1 | tee "$LOG"
BUILD_STATUS=${PIPESTATUS[0]}
set -e

# Happy path: Flutter's own exportArchive succeeded (e.g. on older Xcode,
# or after Apple fixes rsync). Use its .ipa and exit.
if [[ $BUILD_STATUS -eq 0 ]] && [[ -f "$IPA_PATH" ]]; then
    echo "==> flutter build ipa produced $IPA_PATH; no fallback needed."
    rm -f "$LOG"
    exit 0
fi

# If the archive phase itself failed, there's no .app to package — re-raise.
if [[ ! -d "$ARCHIVE_PATH" ]]; then
    echo "error: flutter build ipa failed before producing an .xcarchive." >&2
    echo "       log: $LOG" >&2
    exit "${BUILD_STATUS:-1}"
fi

# Only fall back on the known rsync signature; any other export failure
# should surface so it can be diagnosed rather than silently bypassed.
if ! grep -Eq 'exportArchive Copy failed|--extended-attributes: unknown option|openrsync' "$LOG"; then
    echo "error: flutter build ipa failed with an unrecognised error signature." >&2
    echo "       not falling back — inspect $LOG" >&2
    exit "${BUILD_STATUS:-1}"
fi

echo "==> Detected the Xcode 26 / macOS 26 openrsync bug in exportArchive."
echo "==> Falling back to manual IPA packaging from the signed .xcarchive."

# The archive's .app is already signed (codesign verified during the
# archive phase). We repackage it as a Payload/ zip, which is all an
# App Store .ipa is.
mkdir -p "$IPA_DIR"
rm -f "$IPA_PATH"

WORK="$(mktemp -d -t ios-package)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/Payload"
cp -R "$ARCHIVE_PATH/Products/Applications/Runner.app" "$WORK/Payload/"

codesign --verify --verbose=1 "$WORK/Payload/Runner.app" >&2

( cd "$WORK" && /usr/bin/zip -qry "$IPA_PATH" Payload )

if [[ ! -f "$IPA_PATH" ]]; then
    echo "error: zip step produced no .ipa." >&2
    exit 1
fi

echo "==> $IPA_PATH ($(du -h "$IPA_PATH" | cut -f1))"
rm -f "$LOG"
