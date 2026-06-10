#!/usr/bin/env bash
# Validates the in-repo documentation set (docs/, README.md, CLAUDE.md) so it
# cannot silently re-drift. Four checks:
#   1. No GaiusDB references (the next dev has no access to that MCP server).
#   2. No broken `--project demo-omw` emulator instruction (callables 404 under it).
#   3. No leaked secrets (private keys, .p8 key files, absolute /Users/ paths).
#   4. Every relative Markdown link in the doc set resolves to a real file.
# Invoked locally and from CI. Run from the repo root.
set -euo pipefail

cd "$(dirname "$0")/.."

fail=0
note() { echo "  $1"; }

# --- Check 1: no GaiusDB in checked-in docs --------------------------------
if grep -rInE 'gaiusdb' docs/ README.md CLAUDE.md 2>/dev/null; then
    echo "FAIL: GaiusDB reference found above — the next dev has no access to it." >&2
    fail=1
fi

# --- Check 2: no broken demo-omw emulator instruction ----------------------
# A warning that phrases it as "never demo-omw" is fine; the usable form
# "--project demo-omw" / "project = demo-omw" is not.
if grep -rInE 'project[[:space:]=]+demo-omw' docs/ README.md 2>/dev/null; then
    echo "FAIL: broken 'demo-omw' emulator instruction found above (use omw-ec087)." >&2
    fail=1
fi

# --- Check 3: no leaked secrets in docs/ ------------------------------------
if grep -rInE 'BEGIN (RSA |EC )?PRIVATE KEY|AuthKey_[A-Z0-9]{8,}\.p8|/Users/[a-z]+/' docs/ 2>/dev/null; then
    echo "FAIL: possible secret/local-path leak found above in docs/." >&2
    fail=1
fi

# --- Check 4: relative Markdown links resolve ------------------------------
python3 - <<'PY' || fail=1
import os, re, sys, glob

link_re = re.compile(r'\[[^\]]*\]\(([^)]+)\)')
files = sorted(glob.glob('docs/**/*.md', recursive=True)) + ['README.md']
broken = []
for f in files:
    base = os.path.dirname(f)
    with open(f, encoding='utf-8') as fh:
        text = fh.read()
    for target in link_re.findall(text):
        t = target.strip()
        # skip external, anchors, mailto
        if t.startswith(('http://', 'https://', 'mailto:', '#')):
            continue
        path = t.split('#', 1)[0]          # drop any #anchor
        if not path:
            continue
        resolved = os.path.normpath(os.path.join(base, path))
        if not os.path.exists(resolved):
            broken.append(f"{f}: -> {target} (resolved {resolved})")

if broken:
    print("FAIL: broken relative Markdown links:", file=sys.stderr)
    for b in broken:
        print("  " + b, file=sys.stderr)
    sys.exit(1)
PY

if [[ "$fail" -ne 0 ]]; then
    echo "docs_lint: FAILED" >&2
    exit 1
fi

echo "docs_lint: PASS (no GaiusDB, no demo-omw, no secrets, all links resolve)"
