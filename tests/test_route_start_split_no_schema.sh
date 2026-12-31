#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Hermetic. #4681: a split run must start without --json-schema
# (the report replaced its cards JSON block, so splits filed no
# cards); card runs keep it (#4519). Checks launch() end to end
# with stub scope/as-worker that record the command.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\nprintf "%%s\\n" "$@" >"%s/cmd.$$"\n' "$T" >"$T/aw"
chmod +x "$T/aw"
ROUTE_OUT=$T AS_WORKER=$T/aw ROUTE_SCOPE="" STATE_DIR=$T \
python3 -I - "$T" <<'PY'
import importlib.machinery as m, importlib.util as u, glob, sys, time
sys.path.insert(0, "modules/runner")
l = m.SourceFileLoader("route_start", "tools/route-start")
s = u.spec_from_loader("route_start", l)
r = u.module_from_spec(s)
l.exec_module(r)
t = sys.argv[1]
def cmd(key):
    for f in glob.glob(t + "/cmd.*"):
        __import__("os").remove(f)
    try:
        r.launch("claude3", key, "prompt")
    except SystemExit:
        pass
    for _ in range(50):
        fs = glob.glob(t + "/cmd.*")
        if fs and open(fs[0]).read():
            return open(fs[0]).read()
        time.sleep(0.1)
    return ""
bad = 0
c = cmd("split-1728")
ok = "claude -p" in c and "--json-schema" not in c
print(("PASS" if ok else "FAIL") + "  split run has no --json-schema")
bad += not ok
c = cmd("4681")
ok = "--json-schema" in c
print(("PASS" if ok else "FAIL") + "  card run keeps --json-schema")
bad += not ok
sys.exit(1 if bad else 0)
PY
