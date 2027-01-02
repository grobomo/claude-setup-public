#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4454 (decision 0315): ASSIGN is the only P0 override; the board shows
# one row per worker; a drifting run is flagged. B= overrides the board
# tool, S= the router (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
B=${B:-"$D/tools/assignments-board"}
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export STATE_DIR=$T/state ROUTE_DB=$T/routes.db ROUTE_WORKERS="claude2 claude6"
export ROUTE_CARDS_CMD="cat $T/cards.json"
mkdir -p "$STATE_DIR/ASSIGN"
cat >"$T/cards.json" <<'J'
[{"number":1199,"labels":[]},{"number":1300,"labels":["assign-of-1199"]},
 {"number":1728,"labels":[]},{"number":1800,"labels":["p0-of-1728"]},
 {"number":5,"labels":["worker-ok"]}]
J
echo 1199 >"$STATE_DIR/ASSIGN/claude6"
printf '{"card":1728,"when":1}' >"$STATE_DIR/P0"
run() {  # run W CARD...: routes.db running rows "W CARD"
  rm -f "$ROUTE_DB"
  python3 -I -c "import sqlite3,sys;sqlite3.connect(sys.argv[1]).execute('CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER, pid INTEGER, state TEXT, pr TEXT)')" "$ROUTE_DB"
  while [ $# -ge 2 ]; do
    python3 -I -c "import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute('INSERT INTO routes VALUES(?,?,0,1,\"running\",NULL)',(int(sys.argv[3]),sys.argv[2]));c.commit()" "$ROUTE_DB" "$1" "$2"; shift 2
  done
}
run claude6 1300 claude2 1800
OUT=$(python3 -I "$B")
chk "claude6 on assign-of-1199 card: on-assignment" 'echo "$OUT" | grep -q "^claude6 A#1199 #1300 on-assignment"'
chk "claude2 on P0 sub-card: on-P0" 'echo "$OUT" | grep -q "^claude2 - #1800 on-P0"'
run claude6 5 claude2 1300
OUT=$(python3 -I "$B")
chk "assigned worker on other card: drifting" 'echo "$OUT" | grep -q "^claude6 .* #5 drifting"'
chk "unassigned worker on assign card under P0: drifting" 'echo "$OUT" | grep -q "^claude2 .* #1300 drifting"'
run claude2 5
OUT=$(python3 -I "$B")
chk "unassigned worker on non-P0 card under P0: drifting" 'echo "$OUT" | grep -q "^claude2 - #5 drifting"'
chk "idle assigned worker: assigned-idle" 'echo "$OUT" | grep -q "^claude6 A#1199 - assigned-idle"'
rm -f "$STATE_DIR/P0"; run
OUT=$(python3 -I "$B")
chk "no P0, no run: idle" 'echo "$OUT" | grep -q "^claude2 - - idle"'
OUT=$(python3 -I "$B" | awk 'length>38')
chk "lines fit 38 columns" '[ -z "$OUT" ]'
# router: Router.may under P0 (the rule the board copies)
cat >"$T/may.py" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("rc", sys.argv[1]); sp = importlib.util.spec_from_loader("rc", l)
m = importlib.util.module_from_spec(sp); l.exec_module(m)
R = m.Router.__new__(m.Router)
R.assigns = {"claude6": 1199}
R.single = lambda x: False; R.fits = lambda w, x: True; R.file_overlap = lambda x: False
R.too_small = lambda w, x: False; R.remote_for_local = lambda w, x: False; R.local_for_remote = lambda w, x: False
R.pool_now = []; R.busy_now = {"claude6"}
R.all_held = lambda w, n: False  # #4874: no PR lookup here
p0 = {"card": 1728}
c = lambda n, l: {"number": n, "labels": ["worker-ok"] + l}
out = []
out.append(R.may("claude2", c(5, []), p0))
out.append(R.may("claude2", c(1300, ["assign-of-1199"]), p0))
out.append(R.may("claude2", c(1800, ["p0-of-1728"]), p0))
out.append(R.may("claude6", c(1300, ["assign-of-1199"]), p0))
out.append(R.may("claude6", c(1800, ["p0-of-1728"]), p0))
print(*out)
PY
OUT=$(python3 -I "$T/may.py" "$S" 2>&1 | tail -1)
chk "may: unassigned refused non-P0 and assign card; P0 ok; assigned ok on assign-of-N, refused P0" '[ "$OUT" = "False False True True False" ]'
# drift_alarm with a fake board: a drifting row gives the alarm key and message
mkdir -p "$T/fk"; cp "$D/tools/worker-alarm" "$D/tools/ci_state.py" "$D/tools/board_repo.py" "$T/fk/"
printf '#!/bin/sh\necho %s\n' "'[{\"worker\":\"claude2\",\"card\":77,\"assign\":1199,\"state\":\"drifting\"},{\"worker\":\"claude6\",\"card\":5,\"assign\":1199,\"state\":\"ok\"}]'" >"$T/fk/assignments-board"
chmod +x "$T/fk/assignments-board"
cat >"$T/drift.py" <<'PY'
import importlib.machinery as M, importlib.util as U, sys
sys.path.insert(0, sys.argv[2])
l = M.SourceFileLoader("wa", sys.argv[1]); sp = U.spec_from_loader("wa", l)
m = U.module_from_spec(sp); l.exec_module(m)
r = m.drift_alarm(["claude2", "claude6"])
print(sorted(r), r.get("flow:drift:claude2", (0, ""))[1])
PY
OUT=$(python3 -I "$T/drift.py" "$T/fk/worker-alarm" "$D/tools" 2>&1 | tail -1)
W="['flow:drift:claude2'] DRIFT: claude2 runs #77, not its assignment (A#1199) or a P0 card"
chk "drift_alarm: drifting row -> key and message, ok row silent" '[ "$OUT" = "$W" ]'
echo "passed $P failed $F"; [ "$F" -eq 0 ]
