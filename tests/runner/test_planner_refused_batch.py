"""#3395: a gate refusal that quotes a line of card 2 of 3 drops
only card 2; cards 1 and 3 are posted. A '(part of #N)' title end
is not posted. #3479: a reason naming a path only one card has, or
#N it adopts, drops that card. Ends with a run-mutation check that undoes the fix."""
import json
import os
import subprocess
import sys
import tempfile
import atexit
import shutil

D = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RUN = os.path.join(D, "modules", "runner", "start-planner-run")
fails = []


def check(ok, name):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
cards = [{"number": 1728, "state": "OPEN", "status": "Now",
          "labels": ["P0"], "title": "P0"}]
items = [
    {"step": "C1", "title": "first fix (part of #1728)",
     "files": ["tools/a"], "accept": "alpha test passes"},
    {"step": "C2", "title": "second fix",
     "files": ["tools/b"], "accept": "bravo claim was verified"},
    {"step": "C3", "title": "third fix",
     "files": ["tools/c"], "accept": "charlie test passes"},
]
for name, v in (("cards.json", cards), ("items.json", items)):
    with open(os.path.join(T, name), "w") as f:
        json.dump(v, f)
open(os.path.join(T, "log"), "w").close()
say = os.path.join(T, "say")
# fake post: refuses, on every try, any text holding card 2's line
with open(say, "w") as f:
    f.write("#!/bin/sh\n"
            f"n=$(cat {T}/n 2>/dev/null || echo 0); echo $((n+1)) > {T}/n\n"
            'if grep -q "bravo claim" "$5"; then\n'
            "  printf 'refused by the evidence gate (#1607):\\n"
            "  - check-claims refused: \"Acceptance: bravo claim was"
            " verified\" has no source\\n' >&2\n  exit 2\nfi\n"
            f'cp "$5" {T}/posted.md\n')
os.chmod(say, 0o755)
rev = os.path.join(T, "rev")
with open(rev, "w") as f:
    f.write("#!/bin/sh\ncat >/dev/null\necho 'Plan: no p0-of-1728 card is startable (evidence 1). Draft cards, stop-the-bleeding first:'\n")
os.chmod(rev, 0o755)
env = dict(os.environ, CLAIM_GATE_HOOK="/nonexistent",
           PLANNER_CHAIN="0",  # #3507: single pass here
           PLANNER_CARDS_CMD=f"cat {T}/cards.json",
           PLANNER_DRAFT_CMD=f"cat {T}/items.json",
           PLANNER_MAIN_LOG_CMD=f"cat {T}/log", PLANNER_POST_CMD=say,
           PLANNER_REVISE_CMD=rev, PLANNER_SCAN_CMD="true",
           PLANNER_ROUTER_STATE=f"{T}/none")
p = subprocess.run([sys.executable, "-I", RUN, "--state-dir",
                    os.path.join(T, "ps")], env=env,
                   capture_output=True, text=True, timeout=60)
try:
    posted = open(os.path.join(T, "posted.md")).read()
except OSError:
    posted = ""
rows = open(os.path.join(T, "ps", "planner-ticks.jsonl")).read()
row = json.loads(rows.splitlines()[-1])
check(p.returncode == 0, f"exit 0 (got {p.returncode}: {p.stderr[-200:]})")
check(row["result"] == "posted", f"result posted (got {row['result']})")
check("first fix" in posted and "alpha test" in posted, "card 1 posted")
check("third fix" in posted and "charlie test" in posted, "card 3 posted")
check(not any(s in posted for s in ("second fix", "tools/b", "bravo")),
      "no line of card 2 posted")
check("(part of #" not in posted, "'(part of #N)' end not posted")
check(row["keys"] == ["C1", "C3"], f"keys C1, C3 (got {row['keys']})")
check("C2" in row["why"], "why names the dropped card")


def case(its, script, tag, cds=None):
    """#3453: run the planner with fake post SCRIPT; (posted, row)."""
    d = os.path.join(T, tag)
    os.makedirs(d)
    with open(os.path.join(d, "cards.json"), "w") as f:
        json.dump(cds or cards, f)
    with open(os.path.join(d, "items.json"), "w") as f:
        json.dump(its, f)
    sp = os.path.join(d, "say")
    with open(sp, "w") as f:
        f.write("#!/bin/sh\n" + script.replace("@D", d))
    os.chmod(sp, 0o755)
    e = dict(env, PLANNER_DRAFT_CMD=f"cat {d}/items.json",
             PLANNER_CARDS_CMD=f"cat {d}/cards.json",
             PLANNER_POST_CMD=sp)
    subprocess.run([sys.executable, "-I", RUN, "--state-dir",
                    os.path.join(d, "ps")], env=e, capture_output=True,
                   text=True, timeout=60)
    try:
        pst = open(os.path.join(d, "posted.md")).read()
    except OSError:
        pst = ""
    r = open(os.path.join(d, "ps", "planner-ticks.jsonl")).read()
    return pst, json.loads(r.splitlines()[-1])


def refuse(reason):
    return ("printf 'refused by the evidence gate (#1607):\\n"
            f"  - {reason}\\n' >&2\nexit 2\n")


# #3453: reason names the step key only, quotes no line
pst, r = case(items, 'if grep -q "second fix" "$5"; then\n'
              + refuse("card C2 has no source") + "fi\n"
              'cp "$5" @D/posted.md\n', "key")
check(r["result"] == "posted" and r["keys"] == ["C1", "C3"],
      f"step key only: C2 dropped (got {r['result']} {r['keys']})")
check("first fix" in pst and "third fix" in pst
      and "second fix" not in pst and "bravo" not in pst,
      "step key only: C1 and C3 posted, no line of C2")

# first refusal names no card; the revised text is refused naming C3
pst, r = case(items, 'if ! grep -q "first fix" "$5"; then\n'
              + refuse("card C3 is unsourced") + "fi\n"
              'if [ ! -f @D/n ]; then touch @D/n\n'
              + refuse("unsourced claim") + "fi\n"
              'cp "$5" @D/posted.md\n', "second")
check(r["result"] == "posted" and r["keys"] == ["C1", "C2"],
      f"second round: C3 dropped (got {r['result']} {r['keys']})")
check("first fix" in pst and "second fix" in pst
      and "third fix" not in pst, "second round: C1 and C2 posted")

# whole word: C2 does not hit C21
its = items[:2] + [dict(items[0], step="C21", title="wide fix",
                        accept="delta test passes")] + items[2:]
pst, r = case(its, 'if grep -q "second fix" "$5"; then\n'
              + refuse("card C2 has no source") + "fi\n"
              'cp "$5" @D/posted.md\n', "word")
check(r["keys"] == ["C1", "C21", "C3"],
      f"C2 does not drop C21 (got {r['keys']})")

# #3479 (1): reason names a path only C2's Files line has
pst, r = case(items, 'if grep -q "second fix" "$5"; then\n'
              + refuse("tools/b is not on main") + "fi\n"
              'cp "$5" @D/posted.md\n', "path")
check(r["result"] == "posted" and r["keys"] == ["C1", "C3"],
      f"own path: C2 dropped (got {r['result']} {r['keys']})")
check("first fix" in pst and "third fix" in pst
      and "second fix" not in pst and "bravo" not in pst,
      "own path: C1 and C3 posted, no line of C2")

# #3479 (2): reason names #42, C3 adopts card 42
c42 = cards + [{"number": 42, "state": "OPEN", "status": "Queued",
                "labels": [], "title": "old card"}]
its = items[:2] + [{"step": "C3", "title": "x", "adopt": 42}]
pst, r = case(its, 'if grep -q "Adopt: #42" "$5"; then\n'
              + refuse("#42 is not startable") + "fi\n"
              'cp "$5" @D/posted.md\n', "adopt", c42)
check(r["result"] == "posted" and r["keys"] == ["C1", "C2"],
      f"adopt #42: C3 dropped (got {r['result']} {r['keys']})")
check("first fix" in pst and "second fix" in pst and "#42" not in pst,
      "adopt #42: C1 and C2 posted")

# #3479 (3): only #1728, or a path two cards share, drops nothing
sh = [dict(items[0], files=["tools/s"]), dict(items[1], files=["tools/s"]),
      items[2]]
for tag, why in (("p0", "#1728 is the p0"), ("shared", "tools/s gone")):
    pst, r = case(sh, refuse(why), tag)
    check(r["result"] == "refused" and r["keys"] == ["C1", "C2", "C3"],
          f"{tag}: no card dropped (got {r['result']} {r['keys']})")

# #3571: file token and word rules, 5 items
def five(**kw):
    its = [{"step": f"D{i}", "title": f"fix number{i}",
            "files": [f"tools/f{i}.sh"], "accept": f"zz{i} runs"}
           for i in range(1, 6)]
    for i, v in kw.items():
        its[int(i[1:]) - 1].update(v)
    return its


def dropped(its, why, tag, hit="number3"):
    # refuse only while a fix line is still there to be dropped
    pst, r = case(its, 'if grep -q "fix '+hit+'" "$5"; then\n'
                  + refuse(why) + "fi\n"
                  'cp "$5" @D/posted.md\n', tag)
    return [k for k in ("D1", "D2", "D3", "D4", "D5")
            if k not in r["keys"]] if r["result"] == "posted" else None


t5 = five(i3={"accept": "survey_summary.py prints totals"})
check(dropped(t5, "survey_summary.py has no source", "tok")
      == ["D3"], "file token held by item 3 only: item 3 marked")
check(dropped(five(), "tools/f2.sh is gone, f2.sh", "base", "number2")
      == ["D2"], "basename: item 2 marked")
two = five(i2={"accept": "survey_summary.py a"},
           i4={"accept": "survey_summary.py b"})
check(dropped(two, "survey_summary.py has no source", "two", "number2") == [],
      "token in two items: none marked")
wd = five(i4={"accept": "totals rounding monthly report"})
check(dropped(wd, "rounding monthly totals are unproven", "words", "number4")
      == ["D4"], "three words, double the next: item 4 marked")
tie = five(i1={"accept": "totals rounding monthly"},
           i5={"accept": "totals rounding monthly"})
check(dropped(tie, "rounding monthly totals are unproven", "tie",
              "number1") == [], "word tie: none marked")

# #3744: a quote only item 1 holds marks item 1 under a paraphrase
q4 = [dict(it, files=["tools/common", "tools/x%d" % i])
      for i, it in enumerate(items + [items[0]], 1)]
q4[3].update(step="C4", title="fourth fix", accept="delta test passes")
pst, r = case(q4, 'if grep -q "first fix" "$5"; then\n'
              + refuse('the plan says it is done: \"Files: tools/common,'
                       ' tools/x1\" shows no source') + "fi\n"
              'cp "$5" @D/posted.md\n', "quote")
check(r["result"] == "posted" and r["keys"] == ["C2", "C3", "C4"],
      f"quote of item 1 only: item 1 marked (got {r['keys']})")
check(all(t in pst for t in ("second fix", "third fix", "fourth fix"))
      and "first fix" not in pst, "quote: other 3 items posted")
# the same quote held by two items marks neither by the quote rule
from importlib.machinery import SourceFileLoader
spr = SourceFileLoader("spr", RUN).load_module()
two_q = [dict(it, files=["tools/common", "tools/x"]) for it in items[:2]]
check(spr.quote_owner(two_q, ['"Files: tools/common, tools/x" bad']) == set(),
      "quote in two items: none marked by the quote rule")
check(spr.quote_owner(q4, ['"Files: tools/common, tools/x1" bad']) == {0},
      "quote in one item: that item marked")

# #3627: a reason quoting the How-to-read line drops that line only
HOWR = ("no evidence entry: each numbered item is a draft card the"
        " router files for one worker to build in one PR")
n_post = ('n=$(cat @D/n 2>/dev/null || echo 0); n=$((n+1));'
          ' echo $n > @D/n; cp "$5" @D/post$n.md\n')


def posts(tag):
    d = os.path.join(T, tag)
    return [open(os.path.join(d, f)).read() for f in sorted(os.listdir(d))
            if f.startswith("post") and f != "posted.md"]


def how_free(t):
    # #3672: the line is now a quote, so allow a leading '"'
    return not any(l.lstrip('"').startswith("How to read this:")
                   for l in t.splitlines())


pst, r = case(items, n_post + 'if [ $n = 1 ]; then\n' + refuse(HOWR)
              + 'fi\ncp "$5" @D/posted.md\n', "how1")
ps = posts("how1")
check(r["result"] == "posted" and r["keys"] == ["C1", "C2", "C3"],
      f"How-to-read refused: all 3 kept (got {r['result']} {r['keys']})")
check(len(ps) == 2 and how_free(ps[1]) and all(
      t in ps[1] for t in ("first fix", "second fix", "third fix")),
      "second post: same 3 items, no How-to-read line")
pst, r = case(items, n_post + 'if [ $n = 1 ]; then\n'
              + refuse('\"C2: second fix\" has no source')
              + 'fi\nif [ $n = 2 ]; then\n' + refuse(HOWR)
              + 'fi\ncp "$5" @D/posted.md\n', "how2")
ps = posts("how2")
check(r["result"] == "posted" and r["keys"] == ["C1", "C3"],
      f"item 2 then How-to-read: C1, C3 (got {r['result']} {r['keys']})")
check(len(ps) == 3 and how_free(ps[2]) and "first fix" in ps[2]
      and "third fix" in ps[2] and "second fix" not in ps[2],
      "third post: items 1 and 3, no How-to-read line")
pst, r = case(items, n_post + 'if [ $n = 1 ]; then\n'
              + refuse('\"C2: second fix\" has no source')
              + 'fi\ncp "$5" @D/posted.md\n', "how3")
ps = posts("how3")
check(ps and not any(how_free(t) for t in ps),
      "no header quoted: every post keeps the How-to-read line")

if not os.environ.get("PRB_MUT"):
    m = subprocess.run(
        [os.path.join(D, "tools", "run-mutation"),
         "modules/runner/start-planner-run",
         "        if len(have) == 1:", "        if False:", "--",
         "env", "PRB_MUT=1", sys.executable, "-I",
         "tests/runner/test_planner_refused_batch.py"],
        cwd=D, capture_output=True, text=True, timeout=300)
    check(m.stdout.startswith("CAUGHT") or "\nCAUGHT" in m.stdout,
          "mutation: no quote match in refused_items -> fails")
    m = subprocess.run(
        [os.path.join(D, "tools", "run-mutation"),
         "modules/runner/start-planner-run",
         "if bad and len(bad) < len(items):", "if False:", "--",
         "env", "PRB_MUT=1", sys.executable, "-I",
         "tests/runner/test_planner_refused_batch.py"],
        cwd=D, capture_output=True, text=True, timeout=300)
    check(m.stdout.startswith("CAUGHT") or "\nCAUGHT" in m.stdout,
          "mutation: undo the drop -> test fails")
    m = subprocess.run(
        [os.path.join(D, "tools", "run-mutation"),
         "modules/runner/start-planner-run",
         "if key and any(re.search(", "if False and any(re.search(", "--",
         "env", "PRB_MUT=1", sys.executable, "-I",
         "tests/runner/test_planner_refused_batch.py"],
        cwd=D, capture_output=True, text=True, timeout=300)
    check(m.stdout.startswith("CAUGHT") or "\nCAUGHT" in m.stdout,
          "mutation: drop the step-key match -> test fails")
    m = subprocess.run(
        [os.path.join(D, "tools", "run-mutation"),
         "modules/runner/start-planner-run",
         "            pats.append(r\"(?<![\\w/.-])\"",
         "            0 and pats.append(r\"(?<![\\w/.-])\"", "--",
         "env", "PRB_MUT=1", sys.executable, "-I",
         "tests/runner/test_planner_refused_batch.py"],
        cwd=D, capture_output=True, text=True, timeout=300)
    check(m.stdout.startswith("CAUGHT") or "\nCAUGHT" in m.stdout,
          "mutation: drop the path match -> test fails")
    m = subprocess.run(
        [os.path.join(D, "tools", "run-mutation"),
         "modules/runner/start-planner-run",
         "            if holds_token(it, tok) and not any(",
         "            if False and not any(", "--",
         "env", "PRB_MUT=1", sys.executable, "-I",
         "tests/runner/test_planner_refused_batch.py"],
        cwd=D, capture_output=True, text=True, timeout=300)
    check(m.stdout.startswith("CAUGHT") or "\nCAUGHT" in m.stdout,
          "mutation: drop the file-token rule -> test fails")
    m = subprocess.run(
        [os.path.join(D, "tools", "run-mutation"),
         "modules/runner/start-planner-run",
         "    out += [how_line()] if how else []",
         "    out += [how_line()]", "--",
         "env", "PRB_MUT=1", sys.executable, "-I",
         "tests/runner/test_planner_refused_batch.py"],
        cwd=D, capture_output=True, text=True, timeout=300)
    check(m.stdout.startswith("CAUGHT") or "\nCAUGHT" in m.stdout,
          "mutation: keep How-to-read after a header refusal -> fails")
sys.exit(1 if fails else 0)
