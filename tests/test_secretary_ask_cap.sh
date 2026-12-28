#!/bin/bash
# #1534: `secretary say` refuses a new ask at SECRETARY_MAX_OPEN_ASKS.
# shellcheck disable=SC2016,SC2034  # eval strings
# Fake gh, no network.
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
printf '#!/bin/bash\necho "[]"\n' > "$T/gh"; chmod +x "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r SECRETARY_DB=$T/s.db LINK_REPO='' BOARD_CMD=
export SECRETARY_MAX_OPEN_ASKS=3
S=$ROOT/tools/secretary
ask() { $S say "o/r#$1" "Pick $1? <!-- ask: a$1|b$1 -->" 2>&1; }
for i in 11 12 13; do ask $i >/dev/null; done
out=$($S open-asks); check "A1 open-asks lists 3, oldest first" '[ "$(echo "$out" | wc -l)" = 3 ] && [[ "$(echo "$out" | head -1)" == *o/r#11 ]]'
out=$(ask 14); rc=$?
check "A2 4th new ask refused, exit 2" '[ $rc -eq 2 ] && [[ "$out" == *"refused: 3 asks open (cap 3)."* ]]'
out=$(ask 11); rc=$?
check "A3 repeat of an open ask still allowed" '[ $rc -eq 0 ]'
out=$($S say o/r#15 'Steps <!-- ask: ok|problem -->' 2>&1); rc=$?
check "A4 Verify buttons exempt" '[ $rc -eq 0 ]'
out=$($S say o/r#16 'Batch <!-- queue-ask:abc --> <!-- ask: go|stop -->' 2>&1); rc=$?
check "A5 approval-queue batch ask exempt" '[ $rc -eq 0 ]'
echo '{"card": 17}' > "$T/P0"
out=$(ask 17); rc=$?
check "A6 the P0 card is exempt" '[ $rc -eq 0 ]'
out=$($S say --no-ask o/r#18 'plain note' 2>&1); rc=$?
check "A7 a comment without an ask is not capped" '[ $rc -eq 0 ]'
out=$(SECRETARY_MAX_OPEN_ASKS=50 ask 19); rc=$?
check "A8 the cap is configurable" '[ $rc -eq 0 ]'

# #3846: local data first, capped gh calls. Fake gh logs each call;
# issues listed in $T/closed answer state=closed.
cat > "$T/gh" <<'G'
#!/bin/bash
echo "$*" >> "$T_LOG"
case "$2" in
  repos/*/issues/*/comments*) echo "[]" ;;
  repos/*/issues/*) n=${2##*/}
    if grep -qx "$n" "$T_CLOSED" 2>/dev/null
    then echo '{"state":"closed"}'
    else echo '{"state":"open"}'; fi ;;
  *) echo "[]" ;;
esac
G
export T_LOG=$T/log T_CLOSED=$T/closed
export SECRETARY_DB=$T/b.db SECRETARY_MAX_OPEN_ASKS=15
rm -f "$T/P0"
$S open-asks >/dev/null  # create the db
python3 -I - "$T/b.db" <<'P'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for i in range(3000):  # old asks, each answered by an item
    n = 1000 + i
    c.execute("INSERT INTO outbox(repo,issue,body,created) VALUES"
              "('o/r',?,'Old? <!-- ask: x|y -->','2026-01-01T00:00:00Z')", (n,))
    c.execute("INSERT INTO items(gh_key,repo,issue,created) VALUES"
              "(?,'o/r',?,'2026-01-02T00:00:00Z')", (f"k{n}", n))
for n in (21, 22):  # 2 open asks
    c.execute("INSERT INTO outbox(repo,issue,body,created) VALUES"
              "('o/r',?,'Open? <!-- ask: p|q -->','2026-12-01T00:00:00Z')", (n,))
c.commit()
P
: > "$T/log"
out=$(ask 30); rc=$?; calls=$(wc -l < "$T/log")
check "B1 3000 old + 2 open: new ask posts, <=3 gh calls" '[ $rc -eq 0 ] && [ "$calls" -le 3 ]'
python3 -I - "$T/b.db" <<'P'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
for n in range(40, 53):  # 13 more: 16 open with #30
    c.execute("INSERT INTO outbox(repo,issue,body,created) VALUES"
              "('o/r',?,'Open? <!-- ask: p|q -->','2026-12-02T00:00:00Z')", (n,))
c.commit()
P
: > "$T/log"
out=$(ask 60); rc=$?; calls=$(wc -l < "$T/log")
check "B2 16 open: new ask refused, gh calls capped" '[ $rc -eq 2 ] && [[ "$out" == *"asks open (cap 15)"* ]] && [ "$calls" -le 41 ]'
out=$(SECRETARY_MAX_OPEN_ASKS=16 ask 61); rc=$?
check "B3 16 open, cap 16: refused" '[ $rc -eq 2 ]'
echo 40 > "$T/closed"
out=$(SECRETARY_MAX_OPEN_ASKS=16 ask 62); rc=$?
check "B4 an ask on a closed issue is not counted" '[ $rc -eq 0 ]'
: > "$T/log"
out=$(SECRETARY_ASK_GH_CALLS=4 SECRETARY_MAX_OPEN_ASKS=17 ask 63); rc=$?; calls=$(wc -l < "$T/log")
check "B5 budget used up: rest count as open, refused" '[ $rc -eq 2 ] && [ "$calls" -le 5 ]'

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
