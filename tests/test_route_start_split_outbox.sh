#!/bin/bash
# shellcheck disable=SC2034,SC2016  # vars are read in eval'd check strings
# #2497: a split start waits (rc 4) while the secretary outbox holds an
# unsent post on the P0 card (its Plan: comment), so the split never
# reads the card without its Plan. Fake gh, temp DB, no network.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<G
#!/bin/bash
echo "\$1 \$2" >>"$T/gh.log"
case "\$1 \$2" in
  "api user") echo owner ;;
  "issue view") cat "$T/issue.json" ;;
  "issue list"|"pr list") echo "[]" ;;
  *) exit 1 ;;
esac
G
printf '#!/bin/bash\necho "[]"\n' > "$T/bin/board"
# launcher stub: the split path has no prompt-only mode; never run claude
printf '#!/bin/bash\necho "$*" >>"%s/launch.log"\n' "$T" > "$T/bin/aw"
chmod +x "$T/bin/gh" "$T/bin/board" "$T/bin/aw"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' > "$T/board.env"
echo '{"state":"OPEN","title":"t","body":"b","labels":[],"comments":[]}' > "$T/issue.json"
export GH=$T/bin/gh BOARD_CONFIG=$T/board.env BOARD_CMD="" \
  ROUTE_START_BOARD_CMD=$T/bin/board AS_WORKER=$T/bin/aw ROUTE_SCOPE='' \
  ROUTE_OUT=$T/ro ROUTE_OWNER=owner STATE_DIR=$T/st
DB=$T/s.db
rs() { : >"$T/gh.log"; : >"$T/launch.log"; rm -f "$T/ro/split-7.prompt"; SECRETARY_DB=$DB python3 -I "$ROOT/tools/route-start" claude2 --split 7 3 2>&1; }
# row SENT [BODY]: one post on card 7, SENT "NULL" = not sent yet
row() { rm -f "$DB"; python3 -I -c "
import sqlite3,sys,time
c=sqlite3.connect(sys.argv[1])
c.execute('CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER, body TEXT, created TEXT, tries INTEGER DEFAULT 0, last_error TEXT, sent_at TEXT, repo TEXT)')
t=time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime(time.time()-60))
c.execute('INSERT INTO outbox(issue,body,created,repo,sent_at) VALUES(7,?,?,?,?)',(sys.argv[3],t,'o/r',None if sys.argv[2]=='NULL' else sys.argv[2]))
c.commit()" "$DB" "$1" "${2:-[L4] Plan: x}"; }

row NULL; out=$(rs); rc=$?
check "S1 unsent Plan post: split waits, rc 4" '[ $rc = 4 ] && grep -q "waiting: outbox has a post for #7" <<<"$out"'
check "S2 no issue read, no prompt (no claude run)" '! grep -q "issue view" "$T/gh.log" && ! test -s "$T/launch.log" \
  && ! test -e "$T/ro/split-7.prompt"'
row 2026-12-15T00:00:00Z; out=$(rs); rc=$?
check "S3 sent post: split launched with a prompt" '[ $rc = 0 ] && grep -q route-split-7 "$T/launch.log" && grep -q DATA- "$T/ro/split-7.prompt"'
rm -f "$DB"; out=$(rs); rc=$?
check "S4 no DB: fail open, split starts" '[ $rc = 0 ] && grep -q route-split-7 "$T/launch.log"'
# #3812: the router's own unsent note does not hold a split
row NULL "[L4 router] note: y"; out=$(rs); rc=$?
check "S7 only an unsent [L4 router] row: split launched" '[ $rc = 0 ] && grep -q route-split-7 "$T/launch.log" && grep -q DATA- "$T/ro/split-7.prompt"'
row NULL "[L4 claude] Plan: x"; out=$(rs); rc=$?
check "S8 unsent [L4 claude] Plan: split waits, rc 4" '[ $rc = 4 ] && grep -q "waiting: outbox has a post for #7" <<<"$out"'
# #3021: planner draft in the prompt only when newer than the manager Plan
cm() { python3 -I -c "
import json,sys
c=[{'author':{'login':'owner'},'body':b} for b in sys.argv[2:]]
json.dump({'state':'OPEN','title':'t','body':'b','labels':[],'comments':c},open(sys.argv[1],'w'))" "$T/issue.json" "$@"; }
rm -f "$DB"
cm "[L4 claude] Plan: M-PLAN-TEXT" "[L4 planner] Plan: P-DRAFT-TEXT"; out=$(rs)
check "S5 planner newer: prompt holds both" 'grep -q "M-PLAN-TEXT" "$T/ro/split-7.prompt" && grep -q "Planner draft cards (not reviewed" "$T/ro/split-7.prompt" && grep -q "P-DRAFT-TEXT" "$T/ro/split-7.prompt"'
cm "[L4 planner] Plan: P-DRAFT-TEXT" "[L4 claude] Plan: M-PLAN-TEXT"; out=$(rs)
check "S6 manager newer: no planner part" 'grep -q M-PLAN-TEXT "$T/ro/split-7.prompt" && ! grep -q P-DRAFT-TEXT "$T/ro/split-7.prompt"'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
