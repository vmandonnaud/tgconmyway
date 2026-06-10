#!/usr/bin/env bash
# Bumps the +N suffix of pubspec.yaml's version line.
#
# Usage:
#   ./scripts/bump_version.sh         # increment +N by 1, keep base
#   ./scripts/bump_version.sh 1.1.0   # set base to 1.1.0, increment +N
#
# $CI_PIPELINE_IID is the authoritative CI-side build number; the +N in
# pubspec.yaml is the human-readable source of truth used for local builds.
set -euo pipefail

PUBSPEC="${PUBSPEC:-pubspec.yaml}"
test -f "$PUBSPEC" || { echo "missing $PUBSPEC" >&2; exit 1; }

current="$(grep -E '^version: ' "$PUBSPEC" | sed 's/^version: //')"
base="${current%+*}"
build="${current##*+}"

if [[ $# -ge 1 ]]; then
    base="$1"
fi

next=$((build + 1))
new="${base}+${next}"

sed -i.bak -E "s/^version: .*/version: ${new}/" "$PUBSPEC"
rm "${PUBSPEC}.bak"

echo "Bumped ${current} -> ${new}"
