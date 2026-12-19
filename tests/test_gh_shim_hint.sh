#!/usr/bin/env bash
# Tests #1473: tools/gh-shim/gh drops the gh "hint:" stderr block.
# Fake real gh prints a hint on stderr. Usage: bash tests/test_gh_shim_hint.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/real"
cat > "$T/real/gh" <<'STUB'
#!/bin/sh
echo "hint: use gh event listen" >&2
echo "  gh event listen --repo X" >&2
echo "" >&2
echo "real error" >&2
echo "OPEN"
exit 3
STUB
chmod +x "$T/real/gh"
export GH_SHIM_SKIP=1 PATH="$T/real:$PATH"
fail=0
out=$("$ROOT/tools/gh-shim/gh" pr view 1 --json state 2>&1); rc=$?
[ "$(echo "$out" | sort)" = "$(printf 'OPEN\nreal error')" ] || { echo "FAIL merged output: $out"; fail=1; }
[ "$rc" = 3 ] || { echo "FAIL exit code $rc"; fail=1; }
raw=$(GH_HINT_FILTER=0 "$ROOT/tools/gh-shim/gh" x 2>&1)
case $raw in *hint:*) ;; *) echo "FAIL off switch"; fail=1;; esac
[ $fail = 0 ] && echo "PASS test_gh_shim_hint"
exit $fail
