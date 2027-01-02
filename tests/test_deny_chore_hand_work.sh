#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #5403: the chore gate refuses a chore's own work only while the given item's
# kind has an agent; no agent = allowed (nudge only); no given item = allowed.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
H=$R/modules/claude/manager-hand-work-guard/deny-chore-hand-work.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ck() { if [ "$1" = ok ]; then echo "ok   $2"; else echo "FAIL $2"; fail=1; fi; }
mkdb() { python3 -I - "$T/q.db" "$1" <<'PY'
import sqlite3, sys
p, st = sys.argv[1:3]
try:
    import os; os.remove(p)
except OSError:
    pass
c = sqlite3.connect(p)
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, status TEXT)")
if st != "none":
    c.execute("INSERT INTO items(kind,status) VALUES('review',?)", (st,))
    c.execute("INSERT INTO items(kind,status) VALUES('alert','given')")
c.commit()
PY
}
export SECRETARY_DB=$T/q.db
echo "echo deep-github-review" > "$T/with"; echo "echo refused-done" > "$T/without"
hook() { # agent-cmd tool command -> stderr in $T/err, exit code
  python3 -I -c 'import json,sys;print(json.dumps({"tool_name":sys.argv[1],"tool_input":{"command":sys.argv[2]}}))' "$2" "$3" |
    CHORE_AGENT="sh $1" python3 -I "$H" 2>"$T/err" >/dev/null; }
mkdb given
hook "$T/with" Bash 'gh pr view 5 --comments'; rc=$?
[ $rc = 2 ] && grep -q 'a chore agent owns this: run tools/chore-agent deep-github-review' "$T/err" && ck ok "agent kind: refused with the text" || ck no "refused"
hook "$T/with" Bash 'cd x && tools/github-review-report'; [ $? = 2 ] && ck ok "report wrapper refused" || ck no "wrapper"
hook "$T/with" Bash 'tools/secretary next'; [ $? = 0 ] && ck ok "secretary call allowed" || ck no "secretary"
hook "$T/with" Bash 'tools/chore-agent deep-github-review'; [ $? = 0 ] && ck ok "chore-agent itself allowed" || ck no "chore-agent"
hook "$T/with" Read 'gh pr view 5'; [ $? = 0 ] && ck ok "non-Bash allowed" || ck no "non-bash"
hook "$T/without" Bash 'gh pr view 5'; [ $? = 0 ] && ck ok "kind without agent: allowed" || ck no "no agent"
mkdb waiting
hook "$T/with" Bash 'gh pr view 5'; [ $? = 0 ] && ck ok "item not given: allowed" || ck no "waiting"
mkdb none
hook "$T/with" Bash 'gh pr view 5'; [ $? = 0 ] && ck ok "no given item: allowed" || ck no "none"
SECRETARY_DB=$T/missing.db hook "$T/with" Bash 'gh pr view 5'; [ $? = 0 ] && ck ok "missing DB fails open" || ck no "missing db"
echo 'not json' | python3 -I "$H"; [ $? = 0 ] && ck ok "bad input fails open" || ck no "bad input"
# real agent list: the deep-github-review kind has an agent in this repo
mkdb given
python3 -I -c 'import json;print(json.dumps({"tool_name":"Bash","tool_input":{"command":"gh run view 1 --log"}}))' |
  python3 -I "$H" 2>"$T/err"; [ $? = 2 ] && grep -q 'tools/chore-agent deep-github-review' "$T/err" && ck ok "fixture queue, real agent list: refusal text" || ck no "real list"
# installer adds the hook
echo '{}' > "$T/s.json"; CLAUDE_SETTINGS=$T/s.json sh "$R/modules/claude/manager-hand-work-guard/install-manager-hand-work-guard.sh" >/dev/null
grep -q deny-chore-hand-work "$T/s.json" && ck ok "installer adds the gate" || ck no "installer"
echo "fail=$fail"; exit $fail
