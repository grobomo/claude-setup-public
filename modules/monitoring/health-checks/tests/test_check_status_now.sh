#!/bin/sh
# Tests for checks/check-status-now.sh (#522): fake status files read
# by the real now_numbers(), fake board. No GitHub needed.
# Usage: sh modules/monitoring/health-checks/tests/test_check_status_now.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-status-now.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/st/status" "$T/other"
cat > "$T/board" <<SH
#!/bin/sh
[ "\$*" = "list" ] || exit 2
[ -f "$T/board.err" ] && { echo "gh: API down" >&2; exit 1; }
cat "$T/board.out"
SH
chmod +x "$T/board"
NOW=1000000
export STATE_DIR="$T/st" STATUS_NOW_BOARD="$T/board"
export STATUS_NOW_TIME=$NOW CLAUDE_STATUS_DIRS="$T/other"
export BOARD_CONFIG="$T/none"
export STATUS_NOW_PRS="$T/nogh"  # never call the real gh
export CUTOVER_STATE="$T/cut"  # #1957: never the real switch
export ROUTE_DB="$T/routes.db"  # absent unless a test makes it (#1080)
fails=0
# line DIR NAME AGE_S TASK: a task line whose step is AGE_S old
line() {
  printf '{"name":"%s","time":%s,"text":"x"}' "$2" $((NOW-$3)) > "$1/$2.json"
  printf '{"time":%s,"task":"%s"}' $((NOW-$3)) "$4" > "$1/$2.task"
}
t() { # name want_rc want_text [grace]
  set +e; out=$("$S" "${4:-1800}" 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"
  then echo "ok   $1"
  else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
B="$T/board.out"
line "$T/st/status" alice 60 "#5 Doing five"
line "$T/other" bob 120 "#7 Doing seven"
printf '#5 [Now] five\n#7 [Now] seven\n#3 [Done] x\n' > "$B"
t "1 match (two dirs) -> ok" 0 "2 cards, 2 fresh"
printf '#5 [Now] five\n#7 [Queued] seven\n' > "$B"
t "2 line names #7, not in Now" 1 "#7 (task line of bob) not in Now"
t "2b only #7 named" 1 "^status vs Now: #7 [^;]*\$"
printf '#5 [Now] five\n#7 [Verify] s\n' > "$B"
t "3 #7 in Verify -> ok (#380)" 0 "Now matches"
line "$T/other" bob 5000 "#7 Doing seven"
printf '#5 [Now] five\n#7 [Now] seven\n' > "$B"
t "4 stale Now card -> fail" 1 "#7 in Now, no task line for 1800s"
t "4b only #7 named" 1 "^status vs Now: #7 in Now[^;]*\$"
line "$T/other" bob 1500 "#7 Doing seven"
t "5 stale under grace -> ok" 0 "2 cards, 1 fresh"
t "5b grace arg is used" 1 "#7 in Now, no task line for 300s" 300
printf '#5 [Now] five\n#9 [Now] nine\n#7 [Queued] s\n' > "$B"
line "$T/other" bob 60 "#7 Doing seven"
t "6 both ways named" 1 "#7 (task line of bob) not in Now; #9 in Now"
touch "$T/board.err"
t "7 board error -> skipped" 0 "skipped: cannot read the board (gh: API down)"
rm "$T/board.err"
export STATUS_NOW_BOARD="$T/missing"
t "8 no board command -> skipped" 0 "skipped: cannot read the board"
export STATUS_NOW_BOARD="$T/board"
unset CLAUDE_STATUS_DIRS
printf 'REPO=o/r\nCLAUDE_STATUS_DIRS=%s\n' "$T/other" > "$T/cfg"
export BOARD_CONFIG="$T/cfg"
printf '#5 [Now] five\n#7 [Now] seven\n' > "$B"
t "9 status dirs from board config" 0 "2 cards, 2 fresh"
# #792: a stale copy's label line is ignored; the check asks for stale mode
cat > "$T/board" <<SH
#!/bin/sh
[ "\$BOARD_STALE_OK" = 1 ] || { echo "no BOARD_STALE_OK" >&2; exit 1; }
printf '(copy 5 min old)\n#5 [Now] five\n#7 [Now] seven\n'
SH
t "10 stale-copy label line: ok, BOARD_STALE_OK=1 passed" 0 "2 cards, 2 fresh"
# #1080: Now card waiting for PR review is not a missing task line
printf '#!/bin/sh\ncat "%s"\n' "$B" > "$T/board"
printf '#5 [Now] five\n#7 [Now] seven\n#8 [Now] eight\n' > "$B"
line "$T/other" bob 5000 "#7 Doing seven"
line "$T/other" carl 5000 "#8 Doing eight"
route() { # CARD STATE PR
  python3 -I -c 'import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute("CREATE TABLE IF NOT EXISTS routes(card INTEGER UNIQUE,worker TEXT,started INTEGER,pid INTEGER,state TEXT,pr TEXT)");c.execute("INSERT OR REPLACE INTO routes(card,state,pr) VALUES(?,?,?)",(int(sys.argv[2]),sys.argv[3],sys.argv[4]));c.commit()' "$ROUTE_DB" "$1" "$2" "$3"
}
t "11 no routes.db -> old behaviour (fail)" 1 "#7 in Now, no task line"
route 7 review 827
route 8 review 830
t "12 both state review -> ok, counted" 0 "2 waiting for review"
route 8 running ""
t "13 #8 running, no line -> fail" 1 "^status vs Now: #8 in Now[^;]*\$"
route 8 "done" 830
t "14 pr set, not running -> skipped" 0 "2 waiting for review"
route 8 review ""
t "14b state review, empty pr -> skipped" 0 "2 waiting for review"
route 8 running 830
t "15 pr set but running -> fail" 1 "#8 in Now"
printf 'junk' > "$ROUTE_DB"
t "16 broken routes.db -> old behaviour" 1 "#7 in Now"
# #763: grace for a just-routed card, open PR as an exception
rm -f "$ROUTE_DB"
printf '#!/bin/sh\ncat "%s.txt"\n' "$T/prs" > "$T/prs"; chmod +x "$T/prs"
export STATUS_NOW_PRS="$T/prs"
printf 'Unrelated (part of #99)\n' > "$T/prs.txt"
printf '#5 [Now] five\n#7 [Queued] seven\n' > "$B"
line "$T/other" bob 60 "#7 Doing seven"
route 7 running ""
python3 -I -c 'import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute("UPDATE routes SET started=? WHERE card=7",(int(sys.argv[2])-120,));c.commit()' "$ROUTE_DB" "$NOW"
t "17 line not in Now, routed 2 min ago -> ok" 0 "Now matches"
mkdir -p "$T/cut/cutover"; echo new > "$T/cut/cutover/builds"
t "17b builds new: recent route row ignored (#1957)" 1 "#7 (task line of bob) not in Now"
rm -rf "$T/cut"
python3 -I -c 'import sqlite3,sys;c=sqlite3.connect(sys.argv[1]);c.execute("UPDATE routes SET started=? WHERE card=7",(int(sys.argv[2])-900,));c.commit()' "$ROUTE_DB" "$NOW"
t "18 routed 15 min ago -> still fails" 1 "#7 (task line of bob) not in Now"
rm -f "$ROUTE_DB"
t "18b no route row -> fails" 1 "#7 (task line of bob) not in Now"
line "$T/other" bob 5000 "#7 Doing seven"
printf '#5 [Now] five\n#7 [Now] seven\n' > "$B"
t "19 stale Now card, no PR -> fails" 1 "#7 in Now, no task line"
printf '#7 Manager card\n' > "$T/prs.txt"
t "20 open PR titled #7 -> ok, counted" 0 "1 waiting for review"
printf 'Fix thing (part of #7)\n' > "$T/prs.txt"
t "21 open PR (part of #7) -> ok" 0 "1 waiting for review"
printf '#77 other\n#70 (part of #17)\n' > "$T/prs.txt"
t "22 PR for other cards (#77, #17) -> fails" 1 "#7 in Now"
printf '#!/bin/sh\nexit 1\n' > "$T/prs"
t "23 PR lookup fails -> no exception" 1 "#7 in Now"
# #763: split run names a P0 card outside Now; blocked card in Now
rm -f "$ROUTE_DB"
printf '#!/bin/sh\nexit 1\n' > "$T/prs"
line "$T/other" bob 60 "#7 Splitting the P0: checking main"
printf '#5 [Now] five\n#7 [Queued] seven\n' > "$B"
t "24 split run line, card not in Now -> ok" 0 "Now matches"
line "$T/other" bob 60 "#7 Doing seven"
t "24b same card, normal line -> fails" 1 "#7 (task line of bob) not in Now"
line "$T/other" bob 5000 "#7 Doing seven"
printf '#5 [Now] five\n#7 [Now] seven {blocked}\n' > "$B"
t "25 blocked Now card, stale line -> ok, counted" 0 "1 waiting for review"
printf '#5 [Now] five\n#7 [Now] seven\n' > "$B"
t "25b not blocked -> fails" 1 "#7 in Now, no task line"
# #763: Queued card with a task line and an open PR (fix run)
printf '#!/bin/sh\ncat "%s.txt"\n' "$T/prs" > "$T/prs"
line "$T/other" bob 60 "#7 Doing seven"
printf '#5 [Now] five\n#7 [Queued] seven\n' > "$B"
printf '#7 Fix run PR\n' > "$T/prs.txt"
t "26 Queued card, open PR #7 -> ok" 0 "Now matches"
printf '#3, #7 two cards\n' > "$T/prs.txt"
t "26b PR title lists #3, #7 -> ok" 0 "Now matches"
printf '#77 other\n' > "$T/prs.txt"
t "26c PR for another card -> still fails" 1 "#7 (task line of bob) not in Now"
printf '#!/bin/sh\nexit 1\n' > "$T/prs"
line "$T/other" bob 5000 "#7 Doing seven"
printf '#5 [Now] five\n#7 [Now] seven\n' > "$B"
# #1957: builds new: stale routes.db rows are not read
route 7 review 827
mkdir -p "$T/cut/cutover"; echo new > "$T/cut/cutover/builds"
t "24 builds new: stale review row ignored (fail as no row)" 1 "#7 in Now"
rm -rf "$T/cut"
# #763: only a card in Queued is "not in Now"
rm -rf "$T/cut"; rm -f "$ROUTE_DB"
line "$T/other" bob 60 "#7 Doing seven"
printf '#5 [Now] five\n' > "$B"
t "26 line names a card gone from the board -> ok" 0 "Now matches"
printf '#5 [Now] five\n#7 [Parked] seven\n' > "$B"
t "26b card in Parked -> ok" 0 "Now matches"
printf '#5 [Now] five\n#7 [Pending approval] s\n' > "$B"
t "26c card in Pending approval -> ok" 0 "Now matches"
printf '#5 [Now] five\n#7 [Queued] seven\n' > "$B"
t "26d card in Queued -> still fails" 1 "#7 (task line of bob) not in Now"
# #763: gh JSON: open PRs and PRs merged in the last hour count
iso() { python3 -I -c 'import sys,time;print(time.strftime("%Y-%m-%dT%H:%M:%SZ",time.gmtime(int(sys.argv[1]))))' "$1"; }
printf '#5 [Now] five\n#7 [Now] seven\n' > "$B"
line "$T/other" bob 5000 "#7 Doing seven"
printf '#!/bin/sh\ncat "%s.txt"\n' "$T/prs" > "$T/prs"
pj() { printf '[{"title":"#7 a","state":"%s","mergedAt":%s}]' "$1" "$2" > "$T/prs.txt"; }
pj MERGED "\"$(iso $((NOW-600)))\""
t "27 PR merged 10 min ago -> ok" 0 "1 waiting for review"
pj MERGED "\"$(iso $((NOW-7200)))\""
t "27b PR merged 2 h ago -> fails" 1 "#7 in Now"
pj CLOSED null
t "27c PR closed unmerged -> fails" 1 "#7 in Now"
pj OPEN null
t "27d PR open (json) -> ok" 0 "1 waiting for review"
# #3899: a fake gh that pages like the real one: --limit N keeps the
# newest N of all PRs; the open PR #7 is older than the newest 100
unset STATUS_NOW_PRS
printf 'REPO=o/r\nCLAUDE_STATUS_DIRS=%s\n' "$T/other" > "$T/cfg"
cat > "$T/gh" <<SH
#!/bin/sh
st=; lim=
while [ \$# -gt 0 ]; do case "\$1" in
  --state) st=\$2; shift;; --limit) lim=\$2; shift;; esac; shift; done
python3 -I - "\$st" "\$lim" "$T/gh.json" <<'PY'
import json, sys
st, lim, f = sys.argv[1], int(sys.argv[2]), sys.argv[3]
allp = json.load(open(f))  # newest first
if st == "all":
    print(json.dumps(allp[:lim]))
else:
    print(json.dumps([p for p in allp if p["state"].lower() == st][:lim]))
PY
SH
chmod +x "$T/gh"
export STATUS_NOW_GH="$T/gh"
python3 -I - "$T/gh.json" "$(iso $((NOW-600)))" "$(iso $((NOW-7200)))" <<'PY'
import json, sys
f, recent, old = sys.argv[1:4]
ps = [{"title": "#9 new%d" % i, "state": "MERGED", "mergedAt": old}
      for i in range(120)]
ps.append({"title": "#7 old open", "state": "OPEN", "mergedAt": None})
json.dump(ps, open(f, "w"))
PY
t "28 open PR older than newest 100 -> ok" 0 "1 waiting for review"
python3 -I - "$T/gh.json" "$(iso $((NOW-600)))" <<'PY'
import json, sys
f, recent = sys.argv[1:3]
ps = [{"title": "#9 n%d" % i, "state": "MERGED", "mergedAt": recent}
      for i in range(3)]
ps.insert(0, {"title": "#7 just merged", "state": "MERGED", "mergedAt": recent})
json.dump(ps, open(f, "w"))
PY
t "28b PR merged in the last hour -> ok" 0 "1 waiting for review"
if [ "$fails" != 0 ]; then echo "$fails failed"; exit 1; fi
echo "all passed"
