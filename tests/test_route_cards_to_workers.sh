#!/bin/bash
# Offline tests for tools/route-cards-to-workers (#239). Board,
# PRs, worker start/stop and /proc are fakes in a temp dir.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $2"; F=$((F+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1" "$OUT"; fi; }

mkdir -p "$T/bin" "$T/proc" "$T/prs"
cat >"$T/bin/cards" <<'EOF'
#!/bin/bash
cat "$RT/cards.json"
EOF
cat >"$T/bin/prs" <<'EOF'
#!/bin/bash
cat "$RT/prs/$2" 2>/dev/null || echo '[]'
EOF
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $1 $2" >>"$RT/log"
[ -e "$RT/start-fails" ] && exit 1
mkdir -p "$RT/proc/4$2"; echo "4$2"
EOF
cat >"$T/bin/stop" <<'EOF'
#!/bin/bash
echo "stop $1 $2" >>"$RT/log"; rm -rf "$RT/proc/$2"
EOF
cat >"$T/bin/act" <<'EOF'
#!/bin/bash
echo "act $*" >>"$RT/log"
EOF
chmod +x "$T"/bin/*
export RT=$T ROUTE_DB=$T/routes.db ROUTE_PROC=$T/proc
export ROUTE_CARDS_CMD=$T/bin/cards ROUTE_PRS_CMD=$T/bin/prs
export ROUTE_START_CMD=$T/bin/start ROUTE_STOP_CMD=$T/bin/stop
export ROUTE_ACT_CMD=$T/bin/act ROUTE_LIMITS=$T/limits.csv
export ROUTE_WORKERS=claude2

reset() { rm -f "$T/routes.db" "$T/log" "$T/start-fails"
  rm -rf "$T/proc"/* "$T/prs"/*; : >"$T/log"; : >"$T/limits.csv"; }
card() { # N STATUS PRIO LABELS(comma) [STATE]
  printf '{"number":%s,"status":"%s","prio":%s,"pin":false,"state":"%s","labels":[%s]}' \
    "$1" "$2" "$3" "${5:-OPEN}" "$4"; }
cards() { local IFS=,; echo "[$*]" >"$T/cards.json"; }
W='"worker-ok"'
r() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; LOG=$(cat "$T/log"); }
rows() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1])
print(" ".join("%s:%s:%s"%r for r in c.execute("select card,worker,state from routes order by card")))' "$T/routes.db"; }

# A: assignment
reset; cards "$(card 5 Queued 3 "$W")" "$(card 6 Queued 1 "$W")" "$(card 7 Queued 0 '"P0"')"
r
chk "A1 idle worker gets top worker-ok card (prio)" '[[ $OUT == *"claude2: gets #6"* ]] && [[ $LOG == *"start claude2 6"* ]]'
chk "A2 unlabelled card never routed" '[[ $LOG != *" 7"* ]]'
chk "A3 card moved to Now + noted" '[[ $LOG == *"act move 6 Now"* && $LOG == *"act note 6 claude2 took"* ]]'
chk "A4 row written running" '[ "$(rows)" = "6:claude2:running" ]'
cards "$(card 5 Queued 3 "$W")" "$(card 6 Now 1 "$W")"; r
chk "A5 busy worker gets nothing more" '[ "$(grep -c "^start" "$T/log")" = 1 ]'

reset; cards "$(card 5 Queued 3 "$W")"; r --dry-run
chk "A6 dry-run: prints, starts nothing, no row" '[[ $OUT == *"gets #5"* ]] && [ -z "$LOG" ] && [ -z "$(rows)" ]'

reset; cards "$(card 5 Now 3 "$W")" "$(card 8 Queued 3 "$W" CLOSED)"; r
chk "A7 only Queued+open cards" '[[ $OUT == *"no worker-ok card"* ]] && [ -z "$LOG" ]'

reset; cards "$(card 5 Queued 3 "$W")"; echo "$(date +%s),85,10,0" >"$T/limits.csv"; r
chk "A8 limits high -> no start" '[[ $OUT == *"limits high"* ]] && [ -z "$LOG" ]'
echo "$(( $(date +%s) - 7200 )),85,10,0" >"$T/limits.csv"; r
chk "A9 stale limit row ignored" '[[ $LOG == *"start claude2 5"* ]]'

reset; cards "$(card 5 Queued 3 "$W")"; touch "$T/start-fails"; r
chk "A10 start fails -> row freed" '[[ $OUT == *"start failed"* ]] && [ -z "$(rows)" ]'

# B: two parallel runs -> one assignment
reset; cards "$(card 5 Queued 3 "$W")"
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $1 $2" >>"$RT/log"; sleep 1; mkdir -p "$RT/proc/4$2"; echo "4$2"
EOF
python3 -I "$S" >"$T/o1" 2>&1 & python3 -I "$S" >"$T/o2" 2>&1; wait
OUT=$(cat "$T/o1" "$T/o2")
chk "B1 parallel runs: one start" '[ "$(grep -c "^start" "$T/log")" = 1 ] && [[ $OUT == *"another route run"* ]]'
cat >"$T/bin/start" <<'EOF'
#!/bin/bash
echo "start $1 $2" >>"$RT/log"
[ -e "$RT/start-fails" ] && exit 1
mkdir -p "$RT/proc/4$2"; echo "4$2"
EOF

# C: life cycle of a route
reset; cards "$(card 5 Queued 3 "$W")" "$(card 9 Queued 3 "$W")"; r
cards "$(card 5 Now 3 "$W")" "$(card 9 Queued 3 "$W")"
rm -rf "$T/proc/45"; echo '[{"number":12,"state":"OPEN","url":"u12"}]' >"$T/prs/5"; : >"$T/log"; r
chk "C1 done + PR -> review, worker stays busy" '[ "$(rows)" = "5:claude2:review" ] && [[ $LOG != *start* ]]'
echo '[{"number":12,"state":"CLOSED","url":"u12"}]' >"$T/prs/5"
cards "$(card 5 Verify 3 "$W")" "$(card 9 Queued 3 "$W")"; r
chk "C2 PR closed -> worker free, next card" '[ "$(rows)" = "9:claude2:running" ]'

reset; cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r
chk "C3 crash, no PR -> note + Queued, fail 1" '[[ $LOG == *"note 5 claude2 ended without a PR (failure 1"* && $LOG == *"move 5 Queued"* && $LOG != *unlabel* ]]'
chk "C3b crash: not re-routed in the same run" '[[ $LOG != *start* ]] && [ -z "$(rows)" ]'
cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r
cards "$(card 5 Queued 3 "$W")"; r; cards "$(card 5 Now 3 "$W")"
rm -rf "$T/proc/45"; : >"$T/log"; r --dry-run
chk "C3c dry-run on a crash: no action, row kept" '[[ $OUT == *"would note 5"* ]] && [ -z "$LOG" ] && [ "$(rows)" = "5:claude2:running" ]'
r
chk "C4 2nd failure -> label removed" '[[ $LOG == *"act unlabel 5"* ]]'

for c in "5 Queued 3 $W" "5 Now 3 \"P1\"" "5 Now 3 $W CLOSED"; do
  reset; cards "$(card 5 Queued 3 "$W")"; r
  read -r n s p l st <<<"$c"; cards "$(card "$n" "$s" "$p" "$l" "$st")"; : >"$T/log"; r
  chk "C5 card '$c' -> worker stopped, row freed" '[[ $LOG == *"stop claude2 45"* ]] && [ -z "$(rows)" ]'
done

# P: tools/route-prs (fake gh, fake config)
RP=${RP:-"$D/tools/route-prs"}
cat >"$T/bin/gh" <<'EOF2'
#!/bin/bash
echo "$*" >"$RT/gh-args"
echo '[{"number":1,"state":"OPEN","url":"u1","headRefName":"claude2/185-x"},
{"number":2,"state":"CLOSED","url":"u2","headRefName":"claude2/18-y"},
{"number":3,"state":"OPEN","url":"u3","headRefName":"claude3/18-z"}]'
EOF2
chmod +x "$T/bin/gh"; echo "PUBLIC_REPO=OWNER/PUB" >"$T/board.env"
p() { OUT=$(GH=$T/bin/gh BOARD_CONFIG=$T/board.env "$RP" "$@" 2>&1); RC=$?; }
p claude2 18
chk "P1 only WORKER/CARD- branches" '[ "$OUT" = "[{\"number\": 2, \"state\": \"CLOSED\", \"url\": \"u2\"}]" ]'
chk "P2 public repo, all states" '[[ $(cat "$T/gh-args") == *"-R OWNER/PUB --state all"* ]]'
p 'a;b' 1
chk "P3 bad worker name -> exit 2" '[ $RC = 2 ]'
: >"$T/board.env"; p claude2 18
chk "P4 no PUBLIC_REPO -> exit 2" '[ $RC = 2 ] && [[ $OUT == *"no PUBLIC_REPO"* ]]'

echo "---"; echo "passed $P, failed $F"
[ "$F" = 0 ]
