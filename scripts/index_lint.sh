#!/usr/bin/env bash
# Lints that every `.where(...).orderBy(...)` chain in lib/ has a declared
# composite index in firestore/firestore.indexes.json. Intentionally
# conservative for Phase 10.3 — validates JSON and surfaces query chains for
# human audit. Phase 10.4 may upgrade this to strict reconciliation.
set -euo pipefail

INDEXES="firestore/firestore.indexes.json"
test -f "$INDEXES" || { echo "missing $INDEXES" >&2; exit 1; }

if ! command -v jq >/dev/null 2>&1; then
    echo "jq is required but not installed" >&2
    exit 1
fi

if ! jq -e '.indexes | length' "$INDEXES" >/dev/null; then
    echo "firestore.indexes.json is not valid JSON or missing .indexes" >&2
    exit 1
fi

count="$(jq '.indexes | length' "$INDEXES")"
echo "firestore.indexes.json: $count indexes"

matches="$(grep -rn --include='*.dart' -E '\.where\(.*\)\s*\.orderBy\(' lib/ 2>/dev/null || true)"
if [[ -n "$matches" ]]; then
    echo "Found .where().orderBy() chains for human audit:"
    echo "$matches" | head -50
fi

exit 0
