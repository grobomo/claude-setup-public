#!/usr/bin/env bash
# Test (#2965): an open "Leak scan findings (P1)" card gets the
# report as a comment; board add runs only when none is open.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat > "$T/board" <<'X'
#!/usr/bin/env bash
echo "$*" >> "$LOG.board"; echo "card #77"
X
cat > "$T/gh" <<'X'
#!/usr/bin/env bash
case "$*" in
  "issue list"*) cat "$OPEN" ;;
  *) echo "$*" >> "$LOG.gh" ;;
esac
X
cat > "$T/sec" <<'X'
#!/usr/bin/env bash
echo "$*" >> "$LOG.sec"
X
chmod +x "$T/board" "$T/gh" "$T/sec"
cat > "$T/drive.py" <<'X'
import importlib.util, sys
sp = importlib.util.spec_from_file_location("s", sys.argv[1])
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
sys.exit(m.main(["x", "--card", sys.argv[2]],
    scan_fn=lambda *a: ["repoA: key in f.txt"],
    modes_fn=lambda: [], review_fn=lambda r: None))
X
fail=0
run() { # $1=open json
  rm -f "$T"/log.*; rm -rf "$T/cache"
  echo "$1" > "$T/open"
  LOG=$T/log OPEN=$T/open GH=$T/gh SECRETARY=$T/sec COMMS_REPO=o/r \
    CACHE=$T/cache python3 -I "$T/drive.py" \
    "$D/modules/monitoring/leak-scan/scan-all-repos-for-leaks.py" \
    "$T/board" >/dev/null 2>&1
}
cnt() { [ -f "$T/log.$1" ] && { grep -c "^add " "$T/log.$1" || true; } || echo 0; }
run '[{"number":2622,"title":"Leak scan findings (P1)"},{"number":5,"title":"Other"}]'
[ "$(cnt board)" = 0 ] && grep -q 'o/r#2622' "$T/log.sec" \
  && echo "ok: open card -> comment, no add" \
  || { echo "FAIL: open card case"; fail=1; }
run '[{"number":5,"title":"Other"}]'
[ "$(cnt board)" = 1 ] && grep -q '^add ' "$T/log.board" \
  && echo "ok: none open -> one add" \
  || { echo "FAIL: none-open case"; fail=1; }
exit $fail
