#!/usr/bin/env bash
# test_status_log.sh - #3896: per-agent status log.
# Step lines append, a task change writes the ***
# line, rotation keeps N files, two parallel
# writers lose no line, the hook stays silent.
set -u
cd "$(dirname "$0")/.." || exit 1
M=modules/claude/continuous-work
R=$M/record-claude-status.py
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T CLAUDE_STATUS_NAME=tw
L=$T/status-log/tw.log
fail=0
ok() { echo "PASS $1"; }
bad() { echo "FAIL $1"; fail=1; }
step() {
  printf '{"tool_name":"Bash","tool_input":'
  printf '{"description":"%s"}}' "$1"
}

out=$(step "Reading the code" | python3 -I $R)
[ -z "$out" ] && ok silent || bad silent
step "Writing tests" | python3 -I $R
n=$(wc -l < "$L")
[ "$n" = 2 ] && ok "two steps" || bad "steps $n"
P='^[0-9-]{10} [0-9:]{8} [A-Z+0-9-]+  '
grep -Eq "${P}Writing tests$" "$L" &&
  ok format || bad format

python3 -I $R --task "#5 Doing a thing"
grep -q '\*\*\* TASK: #5 Doing a thing \*\*\*' \
  "$L" && ok marker || bad marker
python3 -I $R --task "#5 Doing a thing"
c=$(grep -c 'TASK: #5' "$L")
[ "$c" = 1 ] && ok "same task no mark" ||
  bad "same task marked $c"
python3 -I $R --hand "#7 reading your comment"
grep -q 'TASK: #7 reading' "$L" &&
  ok "hand mark" || bad "hand mark"
python3 -I $R --resume >/dev/null
[ "$(grep -c 'TASK: #5' "$L")" = 2 ] &&
  ok "resume mark" || bad "resume mark"
python3 -I $R --task ""
grep -q 'TASK: (none)' "$L" &&
  ok "clear mark" || bad "clear mark"

# rotation: tiny cap, keep 3 files
python3 -I - "$T" <<'PY'
import sys
sys.path.insert(0, "modules/claude/continuous-work")
import status_log as s
for i in range(50):
    s.write(sys.argv[1], "rot", f"line {i:03d}",
            max_bytes=200, keep=3)
PY
k=0
for f in "$T"/status-log/rot.log*; do
  [ -e "$f" ] && k=$((k + 1))
done
[ "$k" = 3 ] && ok "rotation keeps 3" ||
  bad "rotation files $k"
grep -q 'line 049' "$T/status-log/rot.log" &&
  ok "newest in .log" || bad "newest"
big=$(wc -c < "$T/status-log/rot.log.1")
[ "$big" -le 200 ] && ok "cap held" ||
  bad "cap $big"

# two parallel writers, rotation on
cat > "$T/w.py" <<'PY'
import sys
sys.path.insert(0, "modules/claude/continuous-work")
import status_log as s
for i in range(400):
    s.write(sys.argv[1], "par", f"{sys.argv[2]} {i}",
            max_bytes=4000, keep=100)
PY
python3 -I "$T/w.py" "$T" A & a=$!
python3 -I "$T/w.py" "$T" B & b=$!
wait $a $b
tot=$(cat "$T"/status-log/par.log* | wc -l)
uniq=$(cat "$T"/status-log/par.log* |
  awk '{print $4,$5}' | sort -u | wc -l)
[ "$tot" = 800 ] && [ "$uniq" = 800 ] &&
  ok "parallel no loss" ||
  bad "parallel $tot/$uniq"

exit $fail
