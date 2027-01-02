"""#4768: a "Why: planner draft KEY" written mid-line (the real #4257
body is one line) is found by the one shared parser and by all three
sites that use it: tools/board plan_key_title, the planner feed's
why_keys and the router's split-hold key. Own-line forms still work.
"""
import importlib.machinery, importlib.util, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
sys.path.insert(0, os.path.join(ROOT, "tools"))
import planner_why  # noqa: E402

# Line 1 of the #4257 body, as quoted on card #4768.
BODY_4257 = ("tation (drop the topic check) fails it. Why: planner draft "
             "dl-08e79dff. Undo: revert the PR.")
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += not ok


def load(path, name):
    ld = importlib.machinery.SourceFileLoader(name, os.path.join(ROOT, path))
    mod = importlib.util.module_from_spec(importlib.util.spec_from_loader(name, ld))
    ld.exec_module(mod)
    return mod


check("mid-line #4257 body gives the key",
      planner_why.why_keys(BODY_4257) == ["dl-08e79dff"])
check("first_key mid-line", planner_why.first_key(BODY_4257) == "dl-08e79dff")
check("own line still found",
      planner_why.why_keys("x\nWhy: planner draft dl-568bc96f\n") == ["dl-568bc96f"])
check("STEP form mid-line",
      planner_why.why_keys("a. Why: planner draft STEP 2 (dl-0000aaaa)") == ["dl-0000aaaa"])
check("first_key keeps case", planner_why.first_key("Why: planner draft CR-x") == "CR-x")
check("no key: empty", planner_why.first_key("nothing here") == "")
check("a word glued before Why: is no match",
      planner_why.why_keys("xWhy: planner draft dl-1") == [])

board = load("tools/board", "board_t")
check("board add: mid-line Why puts the key in the title",
      board.plan_key_title("Fix it", BODY_4257) == "dl-08e79dff: Fix it")
feed = load("modules/runner/collect-planner-feeds", "feed_t")
check("feed why_keys: mid-line", feed.why_keys(BODY_4257) == ["dl-08e79dff"])
router = open(os.path.join(ROOT, "tools/route-cards-to-workers")).read()
check("router reads the split key with the shared parser",
      'dk = planner_why.first_key(it["body"])' in router)
for p in ("tools/board", "tools/route-cards-to-workers",
          "modules/runner/collect-planner-feeds"):
    src = open(os.path.join(ROOT, p)).read()
    check(f"{p}: no own copy of a line-start Why regex",
          not re.search(r'\^\[?[ \\t\]*]*Why: ?\[?', src))

# #4768 review: the feed finds tools/planner_why.py on its own (no
# sys.path help from the caller), run as a fresh isolated process.
import subprocess  # noqa: E402
r = subprocess.run([sys.executable, "-I", "-c",
    "import importlib.machinery as m,sys;"
    "l=m.SourceFileLoader('f',sys.argv[1]);import importlib.util as u;"
    "mod=u.module_from_spec(u.spec_from_loader('f',l));l.exec_module(mod);"
    "print(mod.why_keys('a. Why: planner draft dl-1. b'))",
    os.path.join(ROOT, "modules/runner/collect-planner-feeds")],
    capture_output=True, text=True, cwd="/")
check("feed imports planner_why without help", r.stdout.strip() == "['dl-1']")
sys.exit(1 if fails else 0)
