#!/bin/bash
# #2978: triage-issue-with-l1 -> master-log. S overrides the script.
# shellcheck disable=SC2034  # used in eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D/modules/l1-support/triage-issue-with-l1}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export STATE_DIR=$T/st MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
export MASTER_LOG_CMD=$D/tools/master-log
J=$T/ml/master.jsonl fail=0
# py CODE: run CODE with the script loaded as m
py() {
  python3 -I -c '
import sys, importlib.machinery as im, importlib.util as iu
l = im.SourceFileLoader("m", sys.argv[1])
m = iu.module_from_spec(iu.spec_from_loader("m", l)); l.exec_module(m)
exec(sys.argv[2])' "$S" "$1"
}
chk() { # NAME COND-EVAL
  if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fail=1; fi
}
lines() { cat "$J" 2>/dev/null | wc -l; }
py 'm.log({"issue":"o/r#1","mode":"triage","posted":True,"priority":"p2","urgent":False})'
chk "quiet run writes no line" '[ "$(lines)" = 0 ]'
py 'm.log({"issue":"o/r#2","mode":"triage","posted":True,"priority":"p1","urgent":True})'
chk "success line" 'grep -q "\"kind\": *\"l1-support.triaged\"" "$J" && grep -q "o/r#2" "$J"'
py 'm.log({"issue":"o/r#3","mode":"ask","posted":False,"error":"boom"})'
chk "failure line level 2" 'tail -1 "$J" | grep -q "l1-support.failed" && tail -1 "$J" | grep -q "\"level\": *2"'
GH_BIN=false py 'sys.exit(m.main(["o/r#4"]))' >/dev/null 2>&1
chk "real failure run logs" 'grep -q "o/r#4" "$J"'
n=$(lines)
for c in /nonexistent/x false; do
  MASTER_LOG_CMD=$c py 'm.log({"issue":"o/r#5","mode":"ask","posted":False,"error":"x"})'
  chk "writer $c: script works, l1.log written" 'grep -q "o/r#5" "$T/st/l1.log"'
done
chk "no master line from bad writers" '[ "$(lines)" = "$n" ]'
exit $fail
