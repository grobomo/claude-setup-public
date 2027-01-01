#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for the clock user job score-user-messages (#4446).
D=$(cd "$(dirname "$0")/.." && pwd)
J="$D/modules/clock/user-jobs-fast.d"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest has every and timeout" \
  "python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d[\"every\"]>=1 and d[\"timeout\"]>0 else 1)' '$J/score-user-messages.json'"
chk "job is executable" "[ -x '$J/score-user-messages' ]"
chk "job listed by jobs.py" \
  "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^score-user-messages'"
cat >"$T/stub.py" <<'PY'
print('{"score":"neutral","strength":0,"cause":"","reason":"r","quote":"hi"}')
PY
mkdir -p "$T/home/.claude/projects/p"
echo '{"type":"user","timestamp":"2099-01-01T00:00:00Z","message":{"content":"hi there"}}' >"$T/home/.claude/projects/p/s.jsonl"
chk "job runs and writes private state" \
  "HOME='$T/home' CLAUDE_SETUP_STATE='$T/st' PLANNED_SCORE_CMD='python3 -I $T/stub.py' '$J/score-user-messages' && for i in \$(seq 100); do [ -s '$T/st/user-sentiment-week.txt' ] && break; sleep 0.2; done && [ -s '$T/st/user-sentiment.jsonl' ] && [ -s '$T/st/user-sentiment-day.txt' ] && [ -s '$T/st/user-sentiment-week.txt' ]"
chk "state files are mode 600" \
  "[ \"\$(stat -c %a '$T/st/user-sentiment.jsonl' '$T/st/user-sentiment-day.txt' | sort -u)\" = 600 ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
