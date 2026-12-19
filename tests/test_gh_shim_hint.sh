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
# Timeout kill must not orphan gh (manager review of #1191).
mkdir -p "$T/slow"
cat > "$T/slow/gh" <<'STUB'
#!/bin/sh
sleep 30
STUB
chmod +x "$T/slow/gh"
start=$(date +%s)
PATH="$T/slow:$PATH" python3 -I -c '
import subprocess, sys
try:
    subprocess.run([sys.argv[1], "x"], capture_output=True, timeout=2)
except subprocess.TimeoutExpired:
    pass
' "$ROOT/tools/gh-shim/gh"
el=$(( $(date +%s) - start ))
[ "$el" -lt 5 ] || { echo "FAIL timeout took ${el}s"; fail=1; }
sleep 0.3
if pgrep -f "$T/slow/gh" >/dev/null; then
    echo "FAIL fake gh left running"; pkill -f "$T/slow/gh"; fail=1
fi
[ $fail = 0 ] && echo "PASS test_gh_shim_hint"
exit $fail
