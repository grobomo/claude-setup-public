#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Hermetic. #4681 (RCA 0164): a split run, started by the real
# tools/route-start, must end with its cards JSON block, so the
# router's split_make files the cards. A stub claude honors
# --json-schema as the headless docs say (the reply goes to
# structured_output; result holds no fence), so a split started
# with the schema files nothing. Also: assign-step and
# peer-verify keep their own ending (no schema), card runs keep
# the schema (#4519), and 3 empty splits in a row raise pain.
# S=router, RS=route-start override (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
RS=${RS:-"$D/tools/route-start"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
mkdir -p "$T/bin" "$T/proc" "$T/state" "$T/out" "$T/xdg/claude-setup"
cat >"$T/bin/claude" <<'PY'
#!/usr/bin/python3 -I
import json, sys
a = sys.argv[1:]
sys.stdin.read()
text = ('Split done.\n```json\n{"cards": [{"title": "Alpha step",'
        ' "body": "Plan: edit tools/alpha-tool"}]}\n```')
if "--json-schema" in a:
    json.loads(a[a.index("--json-schema") + 1])
    rep = {"status": "done", "summary": "filed one card", "questions": []}
    print(json.dumps({"type": "result", "result": rep["summary"],
                      "structured_output": rep}))
else:
    print(json.dumps({"type": "result", "result": text}))
PY
# as-worker stub: run only the claude part of the start script
cat >"$T/bin/aw" <<EOF2
#!/bin/bash
printf '%s\n' "\$5" >"$T/script.\$2"
sleep 0.5  # route-start reads this pid's start time
r=\${5##*exec }
PATH=$T/bin:\$PATH eval "\$r"
EOF2
sh_() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; }
sh_ gh 'case "$1 $2" in "api user") echo owner;; "issue view") echo "{\"state\":\"OPEN\",\"title\":\"t\",\"body\":\"b\",\"labels\":[],\"comments\":[]}";; *) echo "[]";; esac'
sh_ cards 'cat "$RT/cards.json"'
sh_ prs 'echo "[]"'
sh_ start 'echo "start $*" >>"$RT/log"; p=4919; mkdir -p "$RT/proc/$p"; echo "$p 777"'
sh_ stop 'true'
sh_ act 'true'
sh_ review 'echo "verdict: changes"'
sh_ save 'echo saved'
sh_ secretary 'echo "$*" >>"$RT/sec.log"'
sh_ unblock 'exit 0'
sh_ board 'echo "$*" >>"$RT/board.log"; echo "#777"'
sh_ body 'echo x'
sh_ prfiles 'echo "[]"'
sh_ pain 'echo "$*" >>"$RT/pain.log"'
chmod +x "$T"/bin/*
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/board.env"
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc STATE_DIR=$T/state
export ROUTE_UNBLOCK_CMD=$T/bin/unblock XDG_STATE_HOME=$T/xdg
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_REVIEW_WAIT=10 ROUTE_REVIEW_JOBS=$T/jobs
export ROUTE_REVIEW_CMD=$T/bin/review ROUTE_SAVE_CMD=$T/bin/save
export ROUTE_ACT_CMD=$T/bin/act ROUTE_SECRETARY_CMD=$T/bin/secretary
export ROUTE_SPLIT_KICK=off REVIEW_DIR=$T/rev ROUTE_LIMITS=$T/limits.csv
export ROUTE_WORKERS="claude2 claude3" ROUTE_EXAM_AUTO=off
export ROUTE_OUT=$T/out ROUTE_P0_GRACE_S=0 ROUTE_PROPOSE_ADD_WORKER=off
export ROUTE_CARDBODY_CMD=$T/bin/body ROUTE_BOARD_CMD=$T/bin/board
export ROUTE_PR_FILES_CMD=$T/bin/prfiles PAIN_CMD=$T/bin/pain
export GH=$T/bin/gh BOARD_CONFIG=$T/board.env BOARD_CMD=""
export ROUTE_START_BOARD_CMD=$T/bin/cards AS_WORKER=$T/bin/aw
export ROUTE_SCOPE="" ROUTE_OOM_ADJ=0 ROUTE_OWNER=owner
export EXAM=$T/exam; mkdir -p "$EXAM/results"
for w in claude2 claude3; do
  printf 's\t1\t%s\tpass=yes\t5s\tpassed 3 failed 0\n' "$w" >>"$EXAM/results/results.tsv"; done
export ROUTE_MEMINFO=$T/meminfo ROUTE_LOADAVG=$T/loadavg
printf 'MemTotal: 2000000 kB\nMemAvailable: 1000000 kB\n' >"$T/meminfo"
echo "0.5 1.00 1.00 1/200 999" >"$T/loadavg"; : >"$T/limits.csv"
c=',{"number":9,"status":"Now","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok"]}'
for i in $(seq 100 127); do
  c+=",{\"number\":$i,\"status\":\"Verify\",\"prio\":0,\"pin\":false,\"state\":\"OPEN\",\"labels\":[\"worker-ok\",\"p0-of-9\"]}"
done
c+=',{"number":300,"status":"Queued","prio":0,"pin":false,"state":"OPEN","labels":["worker-ok","p0-of-9","blocked"]}'
echo "[${c#,}]" >"$T/cards.json"
printf '{"card":9,"when":%s}' "$(date +%s)" >"$STATE_DIR/P0"
RS() { ROUTE_PROC='' python3 -I "$RS" "$@"; }
wait_out() {  # KEY: the stub run's .out has its JSON line
  for _ in $(seq 50); do grep -q result "$T/out/$1.out" 2>/dev/null && return; sleep 0.1; done; }

# tick 1 starts the split (stub start); the real route-start then
# runs it through the stub claude
OUT=$(python3 -I "$S" 2>&1)
chk "T1 router starts a split of #9" 'grep -q -- "--split 9" "$T/log"'
OUT=$(RS claude2 --split 9 3 2>&1); wait_out split-9
chk "T2 split run started without --json-schema" '[ -s "$T/script.route-split-9" ] && ! grep -q -- --json-schema "$T/script.route-split-9"'
rm -rf "$T/proc"/*; : >"$T/board.log"
echo '{"claude3": 1}' >"$STATE_DIR/p0-standby-seen.json"
OUT=$(python3 -I "$S" 2>&1)
chk "T3 split_make adds the run's card" '[[ $OUT == *"split #9: add Alpha step (part of #9)"* ]] && grep -q "Alpha step" "$T/board.log"'

# other run kinds: only card runs (digits) carry the schema
OUT=$(RS claude3 --peer-verify 2>&1); wait_out peer-verify
chk "K1 peer-verify run has no --json-schema" '[ -s "$T/script.route-peer-verify" ] && ! grep -q -- --json-schema "$T/script.route-peer-verify"'
OUT=$(ROUTE_PROC='' python3 -I - "$RS" <<'PY'
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("rs", sys.argv[1]); s = u.spec_from_loader("rs", l)
r = u.module_from_spec(s); l.exec_module(r)
for k in ("4681", "assign-step-4681", "split-4681"):
    r.launch("claude3", k, "p")
PY
)
wait_out 4681; wait_out assign-step-4681
chk "K2 card run keeps --json-schema" 'grep -q -- --json-schema "$T/script.route-4681"'
chk "K3 assign-step run has no --json-schema" '[ -s "$T/script.route-assign-step-4681" ] && ! grep -q -- --json-schema "$T/script.route-assign-step-4681"'

# 3 ended splits in a row with 0 cards -> one idle_with_work pain
: >"$T/pain.log"
python3 -I - "$T/routes.db" "$(cat "$STATE_DIR/P0")" <<'PY'
import json, sqlite3, sys
c = sqlite3.connect(sys.argv[1])
p0 = json.loads(sys.argv[2])
c.execute("DELETE FROM splits")
for st, made in (("done", 2), ("done", 0), ("done", 0), ("running", 0)):
    c.execute("INSERT INTO splits(key, card, worker, started, pid, st, k, state, made)"
              " VALUES(?, 9, 'claude2', 1, 4919, 777, 3, ?, ?)",
              (f"9 {p0['when']}", st, made))
c.commit()
PY
printf '{"result":"no fence"}' >"$T/out/split-9.out"
rm -rf "$T/proc"/*
OUT=$(python3 -I "$S" 2>&1)
chk "Z1 3rd empty split in a row raises idle_with_work rca.0164" 'grep -q -- "--kind idle_with_work --source rca.0164" "$T/pain.log" && [[ $OUT == *"3 split runs in a row filed 0 cards"* ]]'
export n; n=$(wc -l <"$T/pain.log")
OUT=$(python3 -I "$S" 2>&1)
chk "Z2 no new split end -> no second raise" '[ "$(wc -l <"$T/pain.log")" = "$n" ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
