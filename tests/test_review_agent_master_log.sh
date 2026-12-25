#!/bin/bash
# shellcheck disable=SC2034  # rc is read in eval strings
# Tests for the master-log lines of brief-manager-pr (#2971, part of #1728).
# Fake gh, git, claude, secretary; MASTER_LOG_DIR in a temp dir.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
R=$D/modules/review-agent/brief-manager-pr
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
export STATE_DIR=$T/st PACE_CMD='' BRIEF_REPO=o/r REVIEW_DIR=$T/rev
export MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
A=$T/st/review-agent
LOG=$T/ml/master.jsonl
mkdir -p "$T/bin" "$T/rev"
cat >"$T/bin/git" <<'E'
#!/bin/bash
case "$*" in *"worktree add"*) mkdir -p "${@: -2:1}" ;; esac
exit 0
E
cat >"$T/bin/gh" <<'E'
#!/bin/bash
case "$*" in
  "pr diff"*) echo "diff --git a/a b/a" ;;
  "pr view"*"--json state,headRefOid") echo '{"state":"OPEN","headRefOid":""}' ;;
  "pr view"*) [ -n "${GHFAIL:-}" ] && { echo "SECRET PR TEXT" >&2; exit 1; }
     echo '{"title":"t","body":"b","commits":[],"files":[],"statusCheckRollup":[]}' ;;
esac
E
cat >"$T/bin/claude" <<'E'
#!/bin/bash
cat >/dev/null
if [ -n "${CLFAIL:-}" ]; then echo garbage; else
echo '{"structured_output":{"summary":"does x","risks":[],"tests":"t","verdict":"ok","fixes":[]}}'; fi
E
cat >"$T/bin/sec" <<'E'
#!/bin/bash
[ -n "${SECFAIL:-}" ] && exit 1
echo "brief queued: item 41"
E
printf '#!/bin/sh\nexit 0\n' >"$T/bin/flake"
chmod +x "$T"/bin/*
export GIT=$T/bin/git GH=$T/bin/gh CLAUDE_BIN=$T/bin/claude SECRETARY_CMD=$T/bin/sec FLAKE_CMD=$T/bin/flake
reset() { rm -rf "$T/st" "$T/ml" "$T/rev"/*; mkdir -p "$A"; touch "$A/briefing-on"
  echo '{"pr": 7, "head": "aaaaaaa1", "why": "x", "at": 1}' >"$A/inbox.jsonl"; unset GHFAIL CLFAIL SECFAIL MASTER_LOG_CMD; }
go() { python3 -I "$R" >/dev/null 2>&1; rc=$?; }
n() { [ -f "$LOG" ] && { grep -c "\"kind\": *\"$1\"" "$LOG" || true; } || echo 0; }

reset; go
t "good run: exit 0, one briefed line, no failed" '[ $rc = 0 ] && [ "$(n review-agent.briefed)" = 1 ] && [ "$(n review-agent.failed)" = 0 ]'
t "briefed line: part, level 1, subject = PR number" 'python3 -I -c "import json,sys;l=json.loads(open(sys.argv[1]).readline());sys.exit(not(l[\"part\"]==\"review-agent\" and l[\"level\"]==1 and l[\"subject\"]==\"7\"))" "$LOG"'
reset; CLFAIL=1 go
t "model fails: one failed line level 2, no briefed" '[ $rc = 0 ] && [ "$(n review-agent.failed)" = 1 ] && [ "$(n review-agent.briefed)" = 0 ] && grep -q "\"level\": *2" "$LOG"'
reset; SECFAIL=1 go
t "post fails: one failed line, no briefed" '[ "$(n review-agent.failed)" = 1 ] && [ "$(n review-agent.briefed)" = 0 ]'
reset; GHFAIL=1 go
t "gh fails: failed line, no PR text in it" '[ "$(n review-agent.failed)" = 1 ] && ! grep -q "SECRET PR TEXT" "$LOG"'
reset; rm "$A/briefing-on"; go
t "dry run: nothing posted, no briefed line" '[ "$(n review-agent.briefed)" = 0 ]'
reset; MASTER_LOG_CMD=$T/missing go
t "missing writer: exit 0" '[ $rc = 0 ]'
printf '#!/bin/sh\nexit 3\n' >"$T/badlog"; chmod +x "$T/badlog"
reset; MASTER_LOG_CMD=$T/badlog go
t "failing writer: exit 0" '[ $rc = 0 ]'

# The rules file must give a failed brief level 2 (without it the cap is 1, #2971).
RL=$D/modules/pain
lvl() { python3 -I - "$RL" "$1" "$2" <<'PY'
import sys; sys.path.insert(0, sys.argv[1])
import master_log_rules as m
f = m.Filter(rules_dir=sys.argv[2], raiser=lambda ev, level: None)
print(f.process({"part": "review-agent", "kind": sys.argv[3], "level": 2, "subject": "7", "msg": "x"}, now=1000)["level"])
PY
}
mkdir -p "$T/norules"
t "rules: failed brief gets level 2" '[ "$(lvl "$RL/master-log-rules" review-agent.failed)" = 2 ]'
t "rules: briefed gets level 1" '[ "$(lvl "$RL/master-log-rules" review-agent.briefed)" = 1 ]'
t "rules file removed: failed is capped at 1 (so the check bites)" '[ "$(lvl "$T/norules" review-agent.failed)" = 1 ]'
echo "passed $pass failed $fail"; [ $fail = 0 ]
