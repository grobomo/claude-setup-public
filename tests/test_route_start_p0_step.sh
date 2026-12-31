#!/bin/bash
# shellcheck disable=SC2034,SC2016  # vars are read in eval'd check strings
# #3556: route-start --split hands each split run one free delegate
# step key (p0_step.py). Fake gh, stubbed launch, temp feed and claims.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<G
#!/bin/bash
case "\$1 \$2" in
  "api user") echo owner ;;
  "issue view") if [ -f "$T/nodraft" ]; then echo '{"state":"OPEN","title":"t","body":"b","comments":[]}'; else echo '{"state":"OPEN","title":"t","body":"b","comments":[{"author":{"login":"owner"},"body":"[L4 planner] Plan:\\n1. STEP 1 (dl-x)"}]}'; fi ;;
  "issue list"|"pr list") echo '[]' ;;
  *) exit 1 ;;
esac
G
printf '#!/bin/bash\nexit 0\n' > "$T/bin/aw"  # launcher stub: never run claude
chmod +x "$T/bin/gh" "$T/bin/aw"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' > "$T/board.env"
for i in 1 2 3; do echo "{\"key\":\"dl-s$i\",\"kind\":\"delegate\",\"fact\":\"f$i\"}"; done > "$T/feed"
export GH=$T/bin/gh BOARD_CONFIG=$T/board.env BOARD_CMD="" ROUTE_BOARD=true \
  AS_WORKER=$T/bin/aw ROUTE_SCOPE="" ROUTE_OUT=$T/ro ROUTE_OWNER=owner STATE_DIR=$T/st PLANNER_STATE_DIR=$T/pst \
  P0_STEP_FEED=$T/feed P0_STEP_CLAIMS=$T/claims P0_STEP_TICKS=$T/ticks \
  SECRETARY_DB=$T/none.db
# Old cases use MAX 1: one key per run, as before #3787.
rs() { rm -f "$T/ro/split-9.prompt"; python3 -I "$ROOT/tools/route-start" "$1" --split 9 "${2:-1}" 2>&1; cat "$T/ro/split-9.prompt" 2>/dev/null; }
keyof() { echo "$1" | sed -n 's/^Your step key: \([^ ]*\) .*/\1/p'; }

o1=$(rs claude2); o2=$(rs claude3)
k1=$(keyof "$o1"); k2=$(keyof "$o2")
out="$o1 | $o2"
check "1 two split runs name two different keys" '[ -n "$k1" ] && [ -n "$k2" ] && [ "$k1" != "$k2" ]'
check "1b draft held: file the draft cards first, then one card for the key" 'echo "$o1" | grep -q "Planner draft cards (not reviewed" && echo "$o1" | grep -q "First file the Planner draft cards above.*Then file one more card, for this key only: end its body with \"Why: planner draft $k1\""'
check "1c each asks for its own key only" 'echo "$o1" | grep -q "for this key only: end its body with \"Why: planner draft $k1\"" && ! echo "$o1" | grep -q "$k2"'
o3=$(rs claude4); k3=$(keyof "$o3"); out=$o3
check "2 third run gets the last key" '[ -n "$k3" ] && [ "$k3" != "$k1" ] && [ "$k3" != "$k2" ]'
out=$(rs claude5); rc=$?
check "3 all keys claimed: no key line, split runs" '[ $rc = 0 ] && ! echo "$out" | grep -q "Your step key" && echo "$out" | grep -q "DATA-"'
: > "$T/claims"
cat > "$T/mkdb.py" <<'P'
import sqlite3,sys,time
c=sqlite3.connect(sys.argv[1])
c.execute('CREATE TABLE outbox(id INTEGER PRIMARY KEY, item INTEGER, issue INTEGER, body TEXT, created TEXT, tries INTEGER DEFAULT 0, last_error TEXT, sent_at TEXT, repo TEXT)')
c.execute('INSERT INTO outbox(issue,body,created,repo) VALUES(9,"Plan: x",?,"o/r")',(time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),))
c.commit()
P
python3 -I "$T/mkdb.py" "$T/s.db"
out=$(SECRETARY_DB=$T/s.db python3 -I "$ROOT/tools/route-start" claude2 --split 9 2 2>&1); rc=$?
check "4 outbox post for #9: rc 4, no key claimed" '[ $rc = 4 ] && [ ! -s "$T/claims" ]'
rm -f "$T/feed"
out=$(rs claude2); rc=$?
check "5 no feed file: split runs, no key line" '[ $rc = 0 ] && ! echo "$out" | grep -q "Your step key" && echo "$out" | grep -q "DATA-"'
# #3561: P0_STEP_FEED unset -> STATE_DIR/planner-feed.path names the feed.
mkdir -p "$T/st"; unset P0_STEP_FEED; : > "$T/claims"
for i in 1 2; do echo "{\"key\":\"dl-p$i\",\"kind\":\"delegate\",\"fact\":\"f$i\"}"; done > "$T/pfeed"
echo "$T/pfeed" > "$T/st/planner-feed.path"
out=$(rs claude2); rc=$?; k=$(keyof "$out")
check "6 path file names the feed: key from it" '[ $rc = 0 ] && { [ "$k" = dl-p1 ] || [ "$k" = dl-p2 ]; }'
rm -f "$T/st/planner-feed.path"; : > "$T/claims"
out=$(rs claude2); rc=$?
check "7 no path file: no key line" '[ $rc = 0 ] && ! echo "$out" | grep -q "Your step key"'
: > "$T/st/planner-feed.path"
out=$(rs claude2); rc=$?
check "8 empty path file: no key line, rc 0" '[ $rc = 0 ] && ! echo "$out" | grep -q "Your step key"'
echo "$T/missing" > "$T/st/planner-feed.path"
out=$(rs claude2); rc=$?
check "9 path file names a missing feed: no key line, rc 0" '[ $rc = 0 ] && ! echo "$out" | grep -q "Your step key"'
echo "$T/pfeed" > "$T/st/planner-feed.path"
for i in 1 2; do echo "{\"key\":\"dl-e$i\",\"kind\":\"delegate\",\"fact\":\"f$i\"}"; done > "$T/efeed"
out=$(P0_STEP_FEED=$T/efeed rs claude2); k=$(keyof "$out")
check "10 set P0_STEP_FEED wins over the path file" 'case "$k" in dl-e?) true ;; *) false ;; esac'
# #3578: no draft section: the old one-card line
touch "$T/nodraft"; : > "$T/claims"; echo "$T/pfeed" > "$T/st/planner-feed.path"
out=$(rs claude2); k=$(keyof "$out")
check "11 no draft: old line, no file-first text" '[ -n "$k" ] && echo "$out" | grep -q "Propose exactly one card, for this key only" && ! echo "$out" | grep -q "First file the Planner draft"'
rm -f "$T/nodraft"
# #3578: the main-log file is the newest origin/main subjects
cat > "$T/bin/git" <<'GG'
#!/bin/bash
case "$*" in *"log -300"*) printf 'x dl-p1 y\n'; exit 0 ;; esac
exec /usr/bin/git "$@"
GG
chmod +x "$T/bin/git"; : > "$T/claims"
out=$(PATH=$T/bin:$PATH rs claude2); k=$(keyof "$out")
check "12 main commit names dl-p1: route-start picks dl-p2" '[ "$k" = dl-p2 ]'
# #3578: p0_step.py pick --main-log skips keys main commit subjects name
for i in 1 2; do echo "{\"key\":\"dl-m$i\",\"kind\":\"delegate\",\"fact\":\"f$i\"}"; done > "$T/mfeed"
printf '#3500 something (dl-m1) done\n' > "$T/mlog"
pk() { : > "$T/mc"; python3 -I "$ROOT/modules/runner/p0_step.py" pick --workers w1 --feed "$T/mfeed" --claims "$T/mc" --ticks "$T/none" "$@"; }
out=$(pk --main-log "$T/mlog")
check "13 main-log names dl-m1: dl-m1 skipped, dl-m2 picked" '[ "$out" = "w1 dl-m2" ]'
out=$(pk)
check "14 no --main-log: first key as before" '[ "$out" = "w1 dl-m1" ]'
# #3718: the key line carries the row's uncut title and fact text
long=$(printf 'w%.0s' $(seq 1 400))
printf '{"key":"dl-r1","kind":"delegate","title":"Add {x} flag","fact":"F %s end"}\n' "$long" > "$T/rfeed"
: > "$T/claims"
out=$(P0_STEP_FEED=$T/rfeed rs claude2)
check "15 key line has Request: title and uncut fact (draft form)" 'echo "$out" | grep "^Your step key: dl-r1 " | grep -qF "Request: Add {x} flag F $long end -- Build" && echo "$out" | grep -q "First file the Planner draft"'
touch "$T/nodraft"; : > "$T/claims"
out=$(P0_STEP_FEED=$T/rfeed rs claude2)
check "16 key line has Request: text (one-card form)" 'echo "$out" | grep "^Your step key: dl-r1 " | grep -qF "Request: Add {x} flag F $long end -- Build" && echo "$out" | grep -q "Propose exactly one card"'
check "17 build it, or no card plus the reason when main has it or it cannot be built" 'echo "$out" | grep "^Your step key" | grep -q "Build that request. If main already has it or it cannot be built, file no card for this key and give the reason in your result"'
rm -f "$T/nodraft"
echo '{"key":"dl-z1","kind":"delegate","title":"","fact":""}' > "$T/zfeed"; : > "$T/claims"
out=$(P0_STEP_FEED=$T/zfeed rs claude2); rc=$?
check "18 empty title and fact: no key line, split runs" '[ $rc = 0 ] && ! echo "$out" | grep -q "Your step key" && ! echo "$out" | grep -q "^Request:" && echo "$out" | grep -q "DATA-"'
# #3787, #4523: up to N = MAX keys per split run (env P0_STEP_KEYS_MAX is a lower cap)
for i in 1 2 3 4 5; do echo "{\"key\":\"dl-n$i\",\"kind\":\"delegate\",\"title\":\"T$i\",\"fact\":\"F$i\"}"; done > "$T/nfeed"
keys() { echo "$1" | sed -n 's/^Your step key: \([^ ]*\) .*/\1/p' | sort -u | wc -l; }
rows() { grep -c '"worker": "claude2"' "$T/claims"; }
: > "$T/claims"; rm -f "$T/claims.counts"
out=$(P0_STEP_FEED=$T/nfeed rs claude2 8)
check "19 5 free keys, MAX 8: 5 keys, each with its Request, 5 claim rows" '[ "$(keys "$out")" = 5 ] && [ "$(rows)" = 5 ] && ok=1 && for k in $(echo "$out" | sed -n "s/^Your step key: \(dl-n[0-9]\) .*/\1/p"); do i=${k#dl-n}; echo "$out" | grep "^Your step key: $k " | grep -qF "Request: T$i F$i -- Build" || ok=0; done && [ $ok = 1 ] && echo "$out" | grep -q "Your step keys (#3787, decision 0249): 5. First file the Planner draft"'
: > "$T/claims"; rm -f "$T/claims.counts"
out=$(P0_STEP_FEED=$T/nfeed rs claude2 2)
check "20 MAX 2: 2 keys, 2 claim rows" '[ "$(keys "$out")" = 2 ] && [ "$(rows)" = 2 ]'
head -1 "$T/nfeed" > "$T/n1feed"; : > "$T/claims"; rm -f "$T/claims.counts"
out=$(P0_STEP_FEED=$T/n1feed rs claude2 8)
check "21 1 free key: 1 key, old one-key line" '[ "$(keys "$out")" = 1 ] && [ "$(rows)" = 1 ] && echo "$out" | grep -q "First file the Planner draft cards above.*for this key only"'
: > "$T/claims"; rm -f "$T/claims.counts"
out=$(P0_STEP_KEYS_MAX=1 P0_STEP_FEED=$T/nfeed rs claude2 8)
check "22 P0_STEP_KEYS_MAX=1: 1 key" '[ "$(keys "$out")" = 1 ] && [ "$(rows)" = 1 ]'
out=$(P0_STEP_FEED=$T/gone rs claude2 8); rc=$?
check "23 no feed, MAX 8: old prompt, no key line" '[ $rc = 0 ] && ! echo "$out" | grep -q "Your step key" && echo "$out" | grep -q "DATA-"'
# #4624: pick files no card and spawns nothing; route-start --file-cards
# (the clock job p0-file-cards) files it, in the foreground, with a log
cat > "$T/slowboard" <<B
#!/bin/bash
echo "\$@" >> "$T/board.log"
B
chmod +x "$T/slowboard"
echo "{\"key\":\"dl-u1\",\"kind\":\"delegate\",\"priority\":\"user\",\"title\":\"U\",\"t\":1}" > "$T/ufeed"
LOG=$PLANNER_STATE_DIR/p0-step-file-cards.log
: > "$T/claims"; rm -f "$T/claims.counts" "$T/claims.carded" "$T/board.log" "$LOG"
mkdir -p "$PLANNER_STATE_DIR"; : > "$T/titles"
out=$(P0_STEP_FEED=$T/ufeed ROUTE_BOARD=$T/slowboard P0_STEP_TITLES_CMD="cat $T/titles" P0_STEP_BODY_CMD=true rs claude2 1)
sleep 1
check "24 pick files no card and writes no log" '[ ! -e "$T/board.log" ] && [ ! -s "$LOG" ]'
P0_STEP_FEED=$T/ufeed ROUTE_BOARD=$T/slowboard P0_STEP_TITLES_CMD="cat $T/titles" P0_STEP_BODY_CMD=true python3 -I "$ROOT/tools/route-start" --file-cards
check "25 --file-cards files the key and logs dated lines" 'grep -q "add Queued dl-u1" "$T/board.log" && grep -Eq "^20[0-9-]+T[0-9:]+Z p0_step: dl-u1 card filed" "$LOG"'
# no titles (gh unreadable): fail open, but one dated log line
rm -f "$T/board.log" "$LOG"; : > "$T/claims"; rm -f "$T/claims.carded"
P0_STEP_FEED=$T/ufeed ROUTE_BOARD=$T/slowboard P0_STEP_TITLES_CMD=false python3 -I "$ROOT/tools/route-start" --file-cards
check "26 no titles: nothing filed, one dated log line" '[ ! -e "$T/board.log" ] && grep -Eq "^20[0-9-]+T[0-9:]+Z p0_step: file-cards: card titles unreadable" "$LOG"'
rm -f "$LOG"
P0_STEP_FEED=$T/gone ROUTE_BOARD=$T/slowboard python3 -I "$ROOT/tools/route-start" --file-cards
check "27 no feed: one dated log line" 'grep -Eq "^20[0-9-]+T[0-9:]+Z p0_step: file-cards: no feed" "$LOG"'
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
