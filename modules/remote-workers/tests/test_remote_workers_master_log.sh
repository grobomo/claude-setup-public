#!/bin/bash
# shellcheck disable=SC2034,SC2016  # vars are read in eval'd check strings
# #2969: worker-launch and worker-ctl write master-log lines
# (part remote-workers). Fake backend: the module is imported, the
# claude run is "sleep", the pid check is patched. MASTER_LOG_DIR is a
# temp dir. L=/C= override the files (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
L=${L:-$D/worker-launch}; C=${C:-$D/worker-ctl}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/log WORKER_LAUNCH_STATE=$T/state
F=0
ck() { if eval "$2"; then echo "PASS  $1"; else echo "FAIL  $1"; F=1; fi; }
# usage: drive FILE 'python statements using wl'
drive() { python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys, io
l = m.SourceFileLoader("wl", sys.argv[1]); s = u.spec_from_loader("wl", l)
wl = u.module_from_spec(s); l.exec_module(wl)
wl.run_script = lambda adj, eff="": "sleep 30"
wl.is_route = lambda *a: True
'"$2" "$1" "$3"; }
kinds() { python3 -I -c '
import json,sys
for l in open(sys.argv[1]): print(json.loads(l)["kind"], json.loads(l)["level"], json.loads(l)["subject"])' "$MASTER_LOG_DIR/master.jsonl" 2>/dev/null; }
lines() { kinds | wc -l; }
S='sys.stdin = io.TextIOWrapper(io.BytesIO(b"hi")); rc = wl.start("77"); print(rc)'
drive "$L" "$S" >/dev/null
ck "M1 start: one started line, level 1, subject = worker" '[ "$(kinds)" = "remote-workers.started 1 $(id -un)" ]'
drive "$L" 'sys.stdin = io.TextIOWrapper(io.BytesIO(b"hi")); wl.start("78")' >/dev/null 2>&1
ck "M2 busy start: a failed line" '[ "$(kinds | tail -1)" = "remote-workers.failed 1 $(id -un)" ]'
n=$(lines)
drive "$L" 'wl.stop("77")' >/dev/null 2>&1
ck "M3 stop: one stopped line" '[ "$(kinds | tail -1)" = "remote-workers.stopped 1 $(id -un)" ] && [ $(lines) = $((n+1)) ]'
n=$(lines)
drive "$L" 'wl.stop()' >/dev/null 2>&1
ck "M4 quiet stop (nothing live): no line" '[ $(lines) = $n ]'
# worker-ctl: a failed start is logged, a good one is left to launch
cdrive() { python3 -I -c '
import importlib.machinery as m, importlib.util as u, sys
l = m.SourceFileLoader("wc", sys.argv[1]); s = u.spec_from_loader("wc", l)
wc = u.module_from_spec(s); l.exec_module(wc)
'"$2" "$1"; }
n=$(lines)
cdrive "$C" 'print(wc.logged("w1", 0, "start", "5"))' >/dev/null
ck "M5 ctl rc 0: no line" '[ $(lines) = $n ]'
cdrive "$C" 'print(wc.logged("w1", 3, "start", "5"))' >/dev/null
ck "M6 ctl rc 3: failed line, rc passes through" '[ "$(kinds | tail -1)" = "remote-workers.failed 1 w1" ]'
# master-log missing: same exit codes
n=$(lines)
cdrive "$C" 'wc.MLOG = "/nonexistent/x"; sys.exit(wc.logged("w1", 3, "stop", ""))'; r1=$?
ck "M7 ctl: writer missing, exit code unchanged (3)" '[ $r1 = 3 ] && [ $(lines) = $n ]'
drive "$L" 'wl.MLOG = "/nonexistent/x"; sys.stdin = io.TextIOWrapper(io.BytesIO(b"hi")); sys.exit(wl.start("79"))' >/dev/null; r2=$?
ck "M8 launch: writer missing, start still ok (0)" '[ $r2 = 0 ] && [ $(lines) = $n ]'
drive "$L" 'wl.stop("79")' >/dev/null 2>&1
exit $F
