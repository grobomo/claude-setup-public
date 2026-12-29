"""#3779: a gate reason that names only a card's dl- key (held in
its title) drops that card and posts the others; a second refusal
whose reason matches no card posts the cards as rendered instead of
nothing. The p0 #N, or a key two cards hold, drops none."""
import atexit
import json
import os
import shutil
import subprocess
import sys
import tempfile

D = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RUN = os.path.join(D, "modules", "runner", "start-planner-run")
fails = []
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
cards = [{"number": 1728, "state": "OPEN", "status": "Now",
          "labels": ["P0"], "title": "P0"}]
items = [
    {"step": "C1", "title": "receptionist notes dl-888eea36",
     "files": ["tools/a"], "problem": "p", "found": "f", "approach": "a", "accept": "alpha test passes"},
    {"step": "C2", "title": "pin the router (pin of #1199)",
     "files": ["tools/b"], "problem": "p", "found": "f", "approach": "a", "accept": "bravo test passes"},
    {"step": "C3", "title": "third fix",
     "files": ["tools/c"], "problem": "p", "found": "f", "approach": "a", "accept": "charlie test passes"},
]


def check(ok, name):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


def refuse(reason):
    return ("printf 'refused by the evidence gate (#1607):\\n"
            f"  - {reason}\\n' >&2\nexit 2\n")


def case(its, script, tag):
    d = os.path.join(T, tag)
    os.makedirs(d)
    for name, v in (("cards.json", cards), ("items.json", its)):
        with open(os.path.join(d, name), "w") as f:
            json.dump(v, f)
    open(os.path.join(d, "log"), "w").close()
    sp = os.path.join(d, "say")
    with open(sp, "w") as f:
        f.write("#!/bin/sh\n" + script.replace("@D", d))
    os.chmod(sp, 0o755)
    rv = os.path.join(d, "rev")
    with open(rv, "w") as f:
        f.write("#!/bin/sh\nsed '1,/^Post:$/d'\n")
    os.chmod(rv, 0o755)
    e = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent",
             PLANNER_CHAIN="0", PLANNER_CARDS_CMD=f"cat {d}/cards.json",
             PLANNER_DRAFT_CMD=f"cat {d}/items.json",
             PLANNER_MAIN_LOG_CMD=f"cat {d}/log", PLANNER_POST_CMD=sp,
             PLANNER_REVISE_CMD=rv, PLANNER_SCAN_CMD="true",
             PLANNER_ROUTER_STATE=f"{d}/none")
    subprocess.run([sys.executable, "-I", RUN, "--state-dir",
                    os.path.join(d, "ps")], env=e, capture_output=True,
                   text=True, timeout=60)
    try:
        pst = open(os.path.join(d, "posted.md")).read()
    except OSError:
        pst = ""
    r = open(os.path.join(d, "ps", "planner-ticks.jsonl")).read()
    return pst, json.loads(r.splitlines()[-1])


# (1) the 03:02 reason: only the key, paraphrased
why = ("no evidence entry: The receptionist card dl-888eea36 and"
       " its related notes are part of #1728.")
pst, r = case(items, 'if grep -q "dl-888eea36" "$5"; then\n'
              + refuse(why) + "fi\n" 'cp "$5" @D/posted.md\n', "key")
check(r["result"] == "posted" and r["keys"] == ["C2", "C3"],
      f"key only: C1 dropped (got {r['result']} {r['keys']})")
check("pin the router" in pst and "third fix" in pst
      and "dl-888eea36" not in pst, "key only: C2 and C3 posted")

# (1b) #N in a title marks its card; the p0 #1728 marks none
pst, r = case(items, 'if grep -q "#1199" "$5"; then\n'
              + refuse("#1199 is part of #1728") + "fi\n"
              'cp "$5" @D/posted.md\n', "num")
check(r["keys"] == ["C1", "C3"], f"#1199: C2 dropped (got {r['keys']})")

# (1c) a key two cards hold marks none (refused twice, all kept)
two = [dict(items[0]), dict(items[1], accept="dl-888eea36 a"), items[2]]
pst, r = case(two, refuse("dl-888eea36 has no source"), "shared")
check(r["result"] == "refused" and pst == "",
      f"shared key: nothing dropped (got {r['result']} {r['why']})")

# (2) second refusal names no card: post the cards, not nothing
pst, r = case(items, 'if [ ! -f @D/n2 ]; then\n'
              '  if [ -f @D/n ]; then touch @D/n2; fi; touch @D/n\n'
              + refuse("unsourced claim") + "fi\n"
              'cp "$5" @D/posted.md\n', "second")
check(r["result"] == "posted" and r["keys"] == ["C1", "C2", "C3"],
      f"second unmatched: all 3 posted (got {r['result']} {r['keys']})")
check("third fix" in pst, "second unmatched: rendered cards posted")

print("FAIL" if fails else "PASS", f"{len(fails)} failure(s)")
sys.exit(1 if fails else 0)
