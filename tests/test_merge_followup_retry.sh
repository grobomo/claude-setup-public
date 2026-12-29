#!/bin/bash
# #3915: a review follow-up card that failed to open is retried on the
# next sweep tick; one alert only after the failed tries span 30 min.
cd "$(dirname "$0")/.." || exit 1
exec python3 -I - <<'PY'
import atexit, importlib.machinery, importlib.util, os, shutil
import sys, tempfile
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
os.environ.update(XDG_STATE_HOME=T + "/x", STATE_DIR=T + "/st",
                  REVIEW_DIR=T + "/rv", PR_REPO="o/p", REPO="o/board")
sys.path.insert(0, "tools")
ld = importlib.machinery.SourceFileLoader("sweepmod", "tools/route-merge-green-prs")
mod = importlib.util.module_from_spec(importlib.util.spec_from_loader("sweepmod", ld))
ld.exec_module(mod)
os.makedirs(T + "/rv")
HEAD = "d" * 40
open(f"{T}/rv/pr-7-{HEAD[:12]}-1.md", "w").write(
    "[auto-review] changes\n\nFixes:\n1. tools/x.py: handle the empty case\n")

def stub(name, body):
    p = f"{T}/{name}"
    open(p, "w").write("#!/bin/sh\n" + body)
    os.chmod(p, 0o755)
    return p

adds, alerts, cards = T + "/adds", T + "/alerts", T + "/cards"
open(cards, "w").write("[]")
# board add: exit code from file MODE (fail|ok|twin)
board = stub("board", f'''case "$1" in
cards-json) cat {cards};;
add) echo "$*" >>{adds}
 case "$(cat {T}/mode)" in
 ok) exit 0;; twin) echo "#99 looks like a twin" >&2; exit 3;; *) exit 1;; esac;;
esac
''')
sec = stub("sec", f'echo "$*" >>{alerts}\nexit 0\n')
os.environ.update(BOARD=board, SECRETARY=sec, GH="/bin/false")
fails = 0
def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += not ok
def lines(p):
    return open(p).read().splitlines() if os.path.exists(p) else []
def reset(mode, cardlist="[]"):
    for p in (adds, alerts, T + "/st/review-followup-retry.json"):
        if os.path.exists(p): os.unlink(p)
    open(T + "/mode", "w").write(mode)
    open(cards, "w").write(cardlist)
def tick(sw, t):
    os.environ["SWEEP_NOW"] = str(t)
    sw.retry_followups()
def first(sw, t):
    os.environ["SWEEP_NOW"] = str(t)
    sw.followup_card("PR 7", "7", "5", HEAD, open(f"{T}/rv/pr-7-{HEAD[:12]}-1.md").read())

sw = mod.Sweep("o/p", False)
# 1: add fails once, then passes: next tick opens the card, no alert
reset("fail"); first(sw, 1000)
check("failed add: no alert yet", lines(alerts) == [])
open(T + "/mode", "w").write("ok"); tick(sw, 1060)
check("retry tick: second add made", len(lines(adds)) == 2)
open(cards, "w").write('[{"title":"Review follow-up: PR 7 (part of #5)"}]')
tick(sw, 1120)
check("later tick: no third add", len(lines(adds)) == 2)
check("no alert after recovery", lines(alerts) == [])
# 2: keeps failing: one alert only once tries span 30 min
reset("fail"); first(sw, 1000)
tick(sw, 1000 + 1700)
check("tries span < 30 min: no alert", lines(alerts) == [])
tick(sw, 1000 + 1800)
check("tries span 30 min: one alert", len(lines(alerts)) == 1)
tick(sw, 1000 + 3600)
check("no further tries or alerts", len(lines(alerts)) == 1)
# 3: title matches an existing card: no add
reset("ok", '[{"title":"Review follow-up: PR 7 (part of #5)"}]'); first(sw, 1000)
check("existing title: no add", lines(adds) == [])
# 4: twin refusal still posts on the twin, no alert
reset("twin"); first(sw, 1000)
check("twin: posted on the twin, no alert", any(l.startswith("say") and "#99" in l for l in lines(alerts)) and not any("add-local" in l for l in lines(alerts)))
check("twin: no retry row", not os.path.exists(T + "/st/review-followup-retry.json")
      or open(T + "/st/review-followup-retry.json").read() == "[]")
sys.exit(1 if fails else 0)
PY
