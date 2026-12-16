#!/bin/sh
# Tests for checks/check-manager-role.sh (#539): fake BOARD command and
# a fixture FLAGS file. Usage: sh modules/monitoring/health-checks/tests/test_check_manager_role.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-manager-role.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export FLAGS="$T/flags.jsonl"
: > "$FLAGS"
cat > "$T/board" <<'B'
#!/bin/sh
[ "$1" = cards-json ] || exit 9
cat "$CARDS"
B
chmod +x "$T/board"
export BOARD="$T/board" CARDS="$T/cards.json"
# #617: fake open-issue list (no gh); empty = rule 3 quiet
export ISSUES="echo []"
fails=0
t() { # name want_rc want_text
  set +e; out=$("$S" 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && printf %s "$out" | grep -q -- "$3"
  then echo "ok   $1"
  else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
echo '[{"number":5,"state":"OPEN","status":"Queued","agent":"claude2","labels":["worker-ok"]}]' > "$CARDS"
t "1 clean board -> 0" 0 "ok: 1 cards checked"
echo '[{"number":7,"state":"OPEN","status":"Queued","agent":"claude","labels":[]}]' > "$CARDS"
t "2 #838 manager's Queued card without manager label -> 1 names it" 1 "FAIL #7: manager's Queued card has no manager label"
echo '[{"number":9,"state":"OPEN","status":"Queued","agent":"","labels":[]}]' > "$CARDS"
t "2b #838 unlabelled Queued card is a worker card -> 0" 0 "ok:"
echo 'not json' > "$CARDS"
t "3 unreadable JSON -> 1" 1 "^board unreadable\$"
BOARD=/nonexistent/board t "4 failing BOARD -> 1" 1 "^board unreadable\$"
echo '[{"number":8,"state":"OPEN","status":"Queued","agent":"claude","labels":["manager"]}]' > "$CARDS"
t "5 #838 owner claude with manager label -> 0" 0 "ok:"
[ "$fails" = 0 ] || { echo "$fails failed"; exit 1; }
echo "all passed"
