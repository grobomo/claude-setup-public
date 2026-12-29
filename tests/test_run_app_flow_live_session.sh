#!/bin/bash
# shellcheck disable=SC2034  # rc is read inside the eval in t()
# #3924: tools/run-app-flow writes live frames through live_session
# (stub browser, temp state dir). A helper failure never changes the
# flow's exit code; end() runs also when the flow raises.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RAF=${RAF:-$D/tools/run-app-flow}
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
echo '[{"do":"open"}]' > "$T/flow.json"
export PYTHONPATH=$D/tests/fixtures/stub-playwright CHROME=/stub
export RAF_AGENT=claude9 RAF_CARD=77
# in-process: reads meta right after run(), before atexit could end it
inproc() { python3 -B -c 'import sys,glob,json,importlib.machinery as m,importlib.util as u
l=m.SourceFileLoader("raf",sys.argv[1]);sp=u.spec_from_loader("raf",l);x=u.module_from_spec(sp);l.exec_module(x)
try: x.run([{"do":"open"}],"http://x",sys.argv[2])
except BaseException: pass
print("ENDED",json.load(open(glob.glob(sys.argv[3]+"/*/meta.json")[0]))["ended"])' "$RAF" "$T/out" "$@"; }
run() { python3 -B "$RAF" "$T/flow.json" http://x "$T/out" >/dev/null 2>&1; }
meta() { python3 -I -c 'import json,sys,glob;m=json.load(open(glob.glob(sys.argv[1]+"/*/meta.json")[0]));print(m.get(sys.argv[2]))' "$@"; }

export LIVE_SESSIONS_DIR=$T/s1
run; rc=$?
t "flow passes" '[ $rc = 0 ]'
t "one session folder" '[ "$(ls $T/s1 | wc -l)" = 1 ]'
t "live.jpg written" 'test -s $T/s1/*/live.jpg'
t "meta agent and card" '[ "$(meta $T/s1 agent)/$(meta $T/s1 card)" = claude9/77 ]'
t "meta start_time set" '[ "$(meta $T/s1 start_time)" != None ]'
t "ended set by the flow, not atexit" '[ "$(LIVE_SESSIONS_DIR=$T/s4 inproc $T/s4 | grep ENDED)" = "ENDED True" ]'

export LIVE_SESSIONS_DIR=$T/s2
STUB_FAIL=1 run; rc=$?
t "raising flow keeps its failure" '[ $rc != 0 ]'
t "ended set after raise (in process)" '[ "$(STUB_FAIL=1 LIVE_SESSIONS_DIR=$T/s5 inproc $T/s5 | grep ENDED)" = "ENDED True" ]'

export LIVE_SESSIONS_DIR=$T/s3
STUB_BAD_JPEG=1 run; rc=$?
t "write_frame error: exit unchanged" '[ $rc = 0 ]'

touch "$T/afile"; export LIVE_SESSIONS_DIR=$T/afile/sub
run; rc=$?
t "start error: exit unchanged" '[ $rc = 0 ]'
exit $fail
