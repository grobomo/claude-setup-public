#!/bin/sh
# Tests for the master-log lines of review-rcas.py (#2923, part of #1728).
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf '#!/bin/sh\nexit 3\n' > "$T/bad"
chmod +x "$T/bad"
MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0 python3 -I - "$D" "$T" <<'PY'
import datetime, importlib.util, json, os, sys, types
d, t = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location(
    "r", os.path.join(d, "review-rcas.py"))
r = importlib.util.module_from_spec(spec)
spec.loader.exec_module(r)
r.RCA = os.path.join(t, "rca"); os.makedirs(r.RCA)
for n in ("0001-a", "0002-b", "README"):
    open(os.path.join(r.RCA, n + ".md"), "w").write("rca " + n)
r.STATE = os.path.join(t, "state")
r.STOP_ALL = os.path.join(t, "STOP")
r.reflection.SCOPE = []
r.reflection.CLAUDE = "FAKECLAUDE"
r.BOARD = "FAKEBOARD"
r.SECRETARY = "FAKESEC"
LOG = os.path.join(t, "ml", "master.jsonl")
REPEAT = json.dumps({"classes": [
    {"name": "race", "rcas": ["0001-a.md", "0002-b.md"]}]})
fails = 0

def M(*a):
    import contextlib, io
    with contextlib.redirect_stdout(io.StringIO()):
        return r.main(*a)

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

def fake(open_cards=""):
    def go(c, **kw):
        o = types.SimpleNamespace(returncode=0, stdout="", stderr="")
        if c[0] == "FAKECLAUDE":
            o.stdout = json.dumps({"result": REPEAT,
                                   "total_cost_usd": 0.1})
        elif c[0] == "FAKEBOARD" and c[1] == "list":
            o.stdout = open_cards
        return o
    return go

def lines():
    try:
        return [json.loads(l) for l in open(LOG)]
    except OSError:
        return []

def reset():
    import shutil
    shutil.rmtree(r.STATE, ignore_errors=True)
    shutil.rmtree(os.path.join(t, "ml"), ignore_errors=True)

out = os.path.join(t, "out")
day0 = datetime.datetime(2026, 12, 1, 9, 0)
CARD = "#7 [Queued] process change: race\n"

reset()
rc = M(["--out", out], fake(), day0)
L = lines()
check("card made -> one rca.opened level 1 line (part cards)",
      rc == 0 and len(L) == 1 and L[0]["part"] == "cards"
      and L[0]["kind"] == "rca.opened" and L[0]["level"] == 1)

reset()
M(["--out", out], fake(CARD), day0)
M(["--out", out], fake(CARD), day0 + datetime.timedelta(days=7))
check("open card within deadline -> no line", not lines())
M(["--out", out], fake(CARD), day0 + datetime.timedelta(days=15))
L = lines()
check("open card past deadline -> one level 2 rca.overdue line",
      len(L) == 1 and L[0]["kind"] == "rca.overdue" and L[0]["level"] == 2
      and L[0]["subject"] == "race")

reset()
M(["--out", out], fake(CARD), day0)
M(["--out", out], fake(""), day0 + datetime.timedelta(days=3))
# day 3: card gone, so a new one is made (age restarts at day 3)
rc = M(["--out", out], fake(CARD), day0 + datetime.timedelta(days=10))
check("card made again on day 3: age counts from then, not day 0",
      rc == 0 and not [l for l in lines() if l["kind"] == "rca.overdue"])

reset()
os.environ["MASTER_LOG_CMD"] = os.path.join(t, "bad")
M(["--out", out], fake(CARD), day0)
rc1 = M(["--out", out], fake(CARD), day0 + datetime.timedelta(days=20))
os.environ["MASTER_LOG_CMD"] = os.path.join(t, "missing")
reset()
rc2 = M(["--out", out], fake(), day0)
check("failing or missing writer -> exit code unchanged (0)",
      rc1 == 0 and rc2 == 0)
sys.exit(1 if fails else 0)
PY
