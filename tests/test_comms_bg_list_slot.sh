#!/usr/bin/env bash
# Tests #1397: while the background list refresh runs a slow gh, a
# request-path gh call still gets a GH_SLOTS slot at once (<1 s).
# Fake gh: list reads sleep 3 s, others answer at once. No network.
# Usage: bash tests/test_comms_bg_list_slot.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/gh" <<'SH'
#!/usr/bin/env bash
case "$*" in
  *state=*|*comments\?sort=*) sleep 3; echo '[]' ;;
  *) echo '{}' ;;
esac
SH
chmod +x "$T/gh"
GH="$T/gh" python3 -I - \
  "${SRC:-$ROOT/modules/comms-app/serve-comms-app.py}" <<'PY'
import importlib.util, sys, time
s = importlib.util.spec_from_file_location("m", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.OPEN_STATE.clear()
m._refresh_in_background()   # cold: comments + page 1 in parallel
time.sleep(0.5)              # both slow reads started
t0 = time.time()
m.gh("repos/x/issues/7")     # what /api/issue/N does
dt = time.time() - t0
ok = dt < 1
print(("PASS" if ok else "FAIL") +
      " request gh during refresh: %.1fs (<1 s)" % dt)
sys.exit(0 if ok else 1)
PY
