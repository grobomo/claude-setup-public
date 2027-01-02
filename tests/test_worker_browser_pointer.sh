#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4849: one test per hop: the worker prompt, the fix prompt, the flag
# matcher, the machine answer (image there / missing / asked twice).
D=$(cd "$(dirname "$0")/.." && pwd)
export D
python3 -I - <<'PY'
import importlib.machinery, importlib.util, os, sys, tempfile
D = os.environ["D"]
sys.path.insert(0, D + "/tools")
def load(n):
    l = importlib.machinery.SourceFileLoader(n, D + "/tools/" + n.replace("_", "-"))
    s = importlib.util.spec_from_loader(n, l); m = importlib.util.module_from_spec(s)
    l.exec_module(m); return m
fail = 0
def chk(name, ok):
    global fail
    print(("PASS  " if ok else "FAIL  ") + name); fail += not ok
rs = load("route_start")
p = rs.build_prompt("claude3", 7, {"title": "t", "body": "b"}, None)
chk("H1 worker prompt names the tool and --run", "tools/check-comms-app-browser" in p and "--run SCRIPT DIR" in p)
chk("H2 fix prompt names the tool", "tools/check-comms-app-browser" in rs.FIX_RULES + rs.BROWSER_POINTER)
import browser_pointer as bp
for t in ["this host has no browser", "playwright is not installed", "no JS engine here"]:
    chk("H3 match: " + t, bp.is_no_browser(t))
chk("H3 no match", not bp.is_no_browser("needs a deploy and sudo"))
rc = load("route_cards_to_workers")
class F:
    dry = False
    def __init__(s): s.ev = []
    def act(s, *a): s.ev.append(a)
    def move_ended(s, *a): s.ev.append(("move",) + a)
    def free(s, *a): s.ev.append(("free",) + a)
d = tempfile.mkdtemp(dir=os.environ.get("TMPDIR")); import atexit, shutil; atexit.register(shutil.rmtree, d, True); os.environ["STATE_DIR"] = d
def run(cmd, text="no browser on this host"):
    os.environ["ROUTE_BROWSER_IMAGE_CMD"] = cmd
    f = F(); r = rc.Router.browser_answer(f, 9, "claude2", text) if hasattr(rc, "Router") else None
    return r, f.ev
r, ev = run("true")
chk("H4 image there: answered, relabel", r is True and ("relabel", 9) in ev and any("check-comms-app-browser" in str(e) for e in ev))
r, ev = run("true")
chk("H5 second flag: goes to the manager", r is False)
r, ev = run("sh -c 'echo no such image; exit 1'", "playwright not installed")
chk("H6 image missing: manager, note has podman output", r is False and any("no such image" in str(e) for e in ev))
r, ev = run("true", "needs sudo")
chk("H7 other flag untouched", r is False and ev == [])
sys.exit(1 if fail else 0)
PY
