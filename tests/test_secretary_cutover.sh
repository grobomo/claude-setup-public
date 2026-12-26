#!/bin/bash
# Tests for #1865, #3222: `secretary next` honors the replies cut-over
# switch (plan rebuild-phase-5 step 7). new/retired: comment and issue
# items (HUB_KINDS, the hub owns them) are never given or marked; p0,
# alert, gsu-fail, chat and reminder items still go to the manager.
# old/shadow/missing: every item is given as today.
# Fake gh, temp DB and temp switch dir; no network.
# shellcheck disable=SC2016
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "{}"\n' >"$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r BOARD_CMD='' LINK_REPO=''
export CUTOVER_STATE=$T/st
S="python3 -I $ROOT/tools/secretary"
C="$ROOT/tools/cutover"
fresh() {  # a new DB with one due item for issue 6
  export SECRETARY_DB=$T/$1.db
  $S remind '#6' 2099-01-01 "due item" >/dev/null 2>&1
  python3 -I -c 'import sqlite3, sys; c = sqlite3.connect(sys.argv[1]); c.execute("UPDATE items SET due=NULL"); c.commit()' "$SECRETARY_DB"
}

fresh none
out=$($S next 2>&1)
check "no switch file: next gives the item (old)" 'echo "$out" | grep -q "due item"'
for w in old shadow; do
  fresh "$w"; $C replies "$w" >/dev/null
  out=$($S next 2>&1)
  check "$w: next gives the item" 'echo "$out" | grep -q "due item"'
done
addc() {  # a waiting comment item on issue 7
  python3 -I -c 'import sqlite3, sys; c = sqlite3.connect(sys.argv[1]); c.execute("INSERT INTO items (gh_key, kind, issue, title, body, repo, status, created) VALUES (?,?,?,?,?,?,?,?)", ("k7", "comment", 7, "hub comment", "hub comment", "o/r", "waiting", "2000-01-01T00:00:00Z")); c.commit()' "$SECRETARY_DB"
}
st() { python3 -I -c 'import sqlite3, sys; print(sqlite3.connect(sys.argv[1]).execute("SELECT status, given_at FROM items WHERE kind=?", (sys.argv[2],)).fetchone())' "$SECRETARY_DB" "$1"; }
for w in new retired; do
  fresh "$w"; $C replies "$w" >/dev/null; addc  # drop the reminder: one comment, one p0
  python3 -I -c 'import sqlite3, sys; c = sqlite3.connect(sys.argv[1]); c.execute("DELETE FROM items WHERE kind=?", ("reminder",)); c.commit()' "$SECRETARY_DB"
  $S add-local p0 "urgent p0" "p0 body" >/dev/null 2>&1
  out=$($S status 2>&1)
  check "$w: status counts only the p0 (waiting 1)" 'echo "$out" | grep -q "^waiting 1,"'
  out=$($S next 5 2>&1)
  check "$w: next gives the p0 item" 'echo "$out" | grep -q "urgent p0"'
  check "$w: next gives no comment item" '! echo "$out" | grep -q "hub comment"'
  out=$(st comment)
  check "$w: comment item stays waiting, no given mark" '[ "$out" = "('"'"'waiting'"'"', None)" ]'
done
fresh both; $C replies old >/dev/null; addc
out=$($S next 5 2>&1)
check "old: next gives both reminder and comment" 'echo "$out" | grep -q "due item" && echo "$out" | grep -q "hub comment"'
out=$(python3 -I - "$ROOT" <<'PY'
import ast, sys
def get(p, name):
    for n in ast.parse(open(p).read()).body:
        if isinstance(n, ast.Assign) and getattr(n.targets[0], "id", "") == name:
            return ast.literal_eval(n.value)
r = sys.argv[1]
print(get(r + "/tools/secretary", "HUB_KINDS") == get(r + "/modules/ingest/ingest.py", "KINDS"))
PY
)
check "HUB_KINDS equals KINDS in ingest.py" '[ "$out" = True ]'
fresh back; $C replies new >/dev/null
$C replies old >/dev/null
out=$($S next 2>&1)
check "switch back to old: the kept item is given" 'echo "$out" | grep -q "due item"'
echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
