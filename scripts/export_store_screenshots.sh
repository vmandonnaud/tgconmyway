#!/usr/bin/env bash
# Regenerate the App Store Connect marketing screenshots and copy them
# into the fastlane layout consumed by `fastlane deliver` (or manual ASC
# upload).
#
# The source of truth is `test/goldens/store_screenshots/screenshots_test.dart`
# — a `golden_toolkit` suite tagged `store_screenshots` and excluded from
# the default `flutter test` sweep. Run via this script (or verbatim) before
# each release tag; re-running does not regenerate CI-relevant goldens.
#
# Usage:
#   scripts/export_store_screenshots.sh          # regenerate + copy
#   scripts/export_store_screenshots.sh --check  # just run the suite,
#                                                   skip the copy + diff
#
# Outputs:
#   test/goldens/store_screenshots/goldens/*.png       (golden source)
#   ios/fastlane/screenshots/en-US/APP_IPHONE_67/*.png (fastlane deliver)

set -euo pipefail

MODE="${1:-export}"

SOURCE_DIR="test/goldens/store_screenshots/goldens"
# fastlane deliver expects a `screenshots/<locale>/<DISPLAY_KEY>/*.png`
# layout, with display keys from its `IOS_SCREEN_SIZES` enum. 6.7" iPhone
# → APP_IPHONE_67. When 6.5"/5.5" composites land, their dirs become
# APP_IPHONE_65/APP_IPHONE_55 siblings under the same locale.
DEST_DIR="ios/fastlane/screenshots/en-US/APP_IPHONE_67"

echo "==> Regenerating screenshot goldens (tagged store_screenshots)"
flutter test test/goldens/store_screenshots/ \
  --tags store_screenshots \
  --update-goldens

if [ "$MODE" = "--check" ]; then
  echo "==> --check mode: not copying into $DEST_DIR"
  exit 0
fi

echo "==> Copying to $DEST_DIR"
mkdir -p "$DEST_DIR"
# Copy only the *.png files, not any other artefacts the test dir may
# accumulate. Preserve the filename so the ordering (01_, 02_, ...) is
# what drives the order shown in ASC.
cp "$SOURCE_DIR"/*.png "$DEST_DIR/"

echo "==> Exported the following screenshots:"
ls -1 "$DEST_DIR"

cat <<'EOF'

==> Next steps before submission
  1. Eyeball each PNG under $DEST_DIR in a file browser.
  2. Run `bundle exec fastlane deliver --skip-binary-upload` (requires a
     Fastfile lane — not yet added to this repo) OR manually drag-drop
     the PNGs into ASC → App Store tab → Screenshots → iPhone 6.7".
  3. If any copy or visual needs a tweak, edit
     test/goldens/store_screenshots/screenshots_test.dart and re-run
     this script — the PNGs regenerate deterministically against the
     bundled DM Sans + GTUltra assets.
EOF
