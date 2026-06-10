#!/usr/bin/env bash
# Fails if any Color(0x...) hex literal is present under lib/features/**.
# Phase 5 (PRD): hardcoded hex is not allowed in feature screens — use
# OmwColors tokens from lib/app/theme.dart instead.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="$ROOT/lib/features"

if grep -rn --include='*.dart' 'Color(0x' "$TARGET" >/dev/null; then
  echo "FAIL: hex color literal(s) found under lib/features/**" >&2
  grep -rn --include='*.dart' 'Color(0x' "$TARGET" >&2 || true
  echo "Move the color into OmwColors (lib/app/theme.dart) and reference it from the feature." >&2
  exit 1
fi

echo "OK: no hex color literals in lib/features/**"
