#!/bin/bash
# #4011: the effort level of a remote worker: worker-ctl allowlist,
# worker-launch --effort + NAME.effort + status, router remote-status
# file. Offline: the scripts are loaded as modules. S=dir mutates a tree.
D=${S:-$(cd "$(dirname "$0")/.." && pwd)}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export D T WORKER_LAUNCH_STATE=$T/state ROUTE_REMOTE_STATUS_DIR=$T/rs STATE_DIR=$T/st
OUT=$(python3 -I - <<'PY'
import importlib.machinery as m, importlib.util as u, json, os, io, contextlib, re
D, T = os.environ["D"], os.environ["T"]
def load(n, p):
    l = m.SourceFileLoader(n, os.path.join(D, p))
    mod = u.module_from_spec(u.spec_from_loader(n, l)); l.exec_module(mod); return mod
def res(n, ok): print(("PASS " if ok else "FAIL ") + n)
ctl = load("ctl", "modules/remote-workers/worker-ctl")
ctl.allowed = lambda: ["claude5"]
ctl.check_user = lambda u, n: None
def parse(c):
    try:
        with contextlib.redirect_stderr(io.StringIO()):
            return ctl.parse(c)
    except SystemExit as e:
        return e.code
res("ctl accepts a listed level", parse("start claude5 7 high") == ("start", ["claude5", "7", "high"]))
res("ctl accepts no level", parse("start claude5 7") == ("start", ["claude5", "7"]))
res("ctl refuses an unknown level", parse("start claude5 7 turbo") == 2)
res("ctl refuses a level on status", parse("status claude5 high") == 2)
rs = load("rs", "tools/route-start")
res("ctl and route-start lists agree", ctl.EFFORTS == rs.EFFORTS)
wl = load("wl", "modules/remote-workers/worker-launch")
res("launch command has --effort high", "--effort high" in wl.run_script("600", "high")
    and "--effort high" in wl.run_script("", "high"))
res("launch command: no level, no flag", "--effort" not in wl.run_script("600", ""))
wl.write_effort("high")
j = json.load(open(os.path.join(wl.STATE, "status", wl.PW.pw_name + ".effort")))
res("launch writes NAME.effort", j["level"] == "high" and j["time"] > 0)
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    wl.status()
res("status returns effort", json.loads(buf.getvalue())["effort"]["level"] == "high")
ro = load("ro", "tools/route-cards-to-workers")
ro.save_remote_effort("claude5", {"time": 5.0, "level": "high"})
p = os.path.join(T, "rs", "claude5.effort")
res("router writes remote-status/NAME.effort", os.path.exists(p) and json.load(open(p)) == {"time": 5.0, "level": "high"})
ro.save_remote_effort("claude6", {"time": 5.0, "level": "turbo"})
res("router ignores a bad level", not os.path.exists(os.path.join(T, "rs", "claude6.effort")))
PY
)
echo "$OUT"
! grep -q '^FAIL' <<<"$OUT" && grep -q '^PASS' <<<"$OUT"
