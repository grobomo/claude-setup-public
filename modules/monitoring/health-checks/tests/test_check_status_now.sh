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
[ "\$*" = "list Now Verify Done" ] || exit 2
[ -f "$T/board.err" ] && { echo "gh: API down" >&2; exit 1; }
cat "$T/board.out"
SH
chmod +x "$T/board"
NOW=1000000
export STATE_DIR="$T/st" STATUS_NOW_BOARD="$T/board"
export STATUS_NOW_TIME=$NOW CLAUDE_STATUS_DIRS="$T/other"
export BOARD_CONFIG="$T/none"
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
printf '#5 [Now] five\n' > "$B"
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
printf '#5 [Now] five\n#9 [Now] nine\n' > "$B"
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
if [ "$fails" != 0 ]; then echo "$fails failed"; exit 1; fi
echo "all passed"
