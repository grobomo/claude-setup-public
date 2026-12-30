#!/bin/sh
# Tests for post-daily-reflection.py (#206): fake board/say.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'EOF'
import importlib.util, os, sys, types
d, t = sys.argv[1], sys.argv[2]
os.environ["STATE_DIR"] = os.path.join(t, "state")  # kept-output, gate log
os.environ["CLAIM_GATE_HOOK"] = "/nonexistent"  # no model call in tests
spec = importlib.util.spec_from_file_location(
    "p", os.path.join(d, "post-daily-reflection.py"))
p = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p)
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

day = os.path.join(t, "2026-12-12")
os.makedirs(day)
open(os.path.join(day, "facts.md"), "w").write("F")
open(os.path.join(day, "patterns.md"), "w").write("P")
open(os.path.join(day, "proposals.md"), "w").write(
    "# Intro\n\ntext\n\n---\n\n## 1. Alpha\n\nA body\n\n---\n\n"
    "## 2. Beta\n\nB body\n")
open(os.path.join(t, "costs.log"), "w").write(
    "2026-12-11 05:00:00 sonnet 9 opus 9\n"
    "2026-12-12 05:00:00 sonnet 0.1 opus 0.4\n")

calls = []
def fake(fail_say=False, fail_board=False):
    n = [300]
    def runner(cmd, **kw):
        calls.append(cmd)
        if cmd[1] == "add":
            n[0] += 1
            return types.SimpleNamespace(
                returncode=1 if fail_board else 0,
                stdout=f"board: #{n[0]} {cmd[3]}\n", stderr="x")
        return types.SimpleNamespace(
            returncode=1 if fail_say else 0, stdout="",
            stderr="say failed")
    return runner

T = "o/r#9"
check("split", p.split_proposals(open(os.path.join(
    day, "proposals.md")).read()) ==
    [("Alpha", "A body"), ("Beta", "B body")])
check("bad target -> 2", p.main([day, "o/r"], fake()) == 2)
os.makedirs(os.path.join(t, "empty"))
check("missing file -> 2",
      p.main([os.path.join(t, "empty"), T], fake()) == 2)
calls.clear()
check("no folder (run skipped, #783) -> 0, nothing posted",
      p.main([os.path.join(t, "nope"), T], fake()) == 0 and not calls)

calls.clear()
check("say fails -> 2", p.main([day, T], fake(fail_say=True)) == 2)
adds = [c for c in calls if c[1] == "add"]
check("2 cards made", len(adds) == 2)
al = [c for c in calls if c[1] == "add-local"]
check("#629 refused say -> alert item",
      len(al) == 1 and al[0][2] == "alert" and "refused" in al[0][3]
      and "say failed" in al[0][4])
check("#584 card: Queued, manager line last, no ask",
      adds[0][2] == "Queued"
      and adds[0][3] == "Reflection: Alpha"
      and adds[0][4].rstrip().endswith("or reject (close with a "
                                       "decision record).")
      and "Manager decides: accept (spec it, worker-ok)" in adds[0][4]
      and "ask:" not in adds[0][4] and "yes|no" not in adds[0][4]
      and "Approve" not in adds[0][4])
check("#584 no card in Waiting on user",
      all(c[2] == "Queued" for c in adds))
check("card: no repo name", "o/r" not in adds[0][4])
check("not marked posted",
      not os.path.exists(os.path.join(day, "posted")))

calls.clear()
check("retry -> 0", p.main([day, T], fake()) == 0)
check("retry: no duplicate cards",
      not [c for c in calls if c[1] == "add"])
say = [c for c in calls if c[1] == "say"]
check("say to target with file",
      len(say) == 1 and say[0][2] == T and say[0][3] == "-F")
body = open(say[0][4]).read()
check("comment: facts, patterns, cards, cost",
      "F" in body and "P" in body and "- #301 Alpha" in body
      and "- #302 Beta" in body and "sonnet 0.1 opus 0.4" in body
      and "9" not in body.split("Cost:")[1].splitlines()[0])

calls.clear()
check("3rd run: already posted -> 0",
      p.main([day, T], fake()) == 0 and not calls)

d2 = os.path.join(t, "2026-12-13"); os.makedirs(d2)
for n in ("facts.md", "patterns.md"):
    open(os.path.join(d2, n), "w").write("x")
open(os.path.join(d2, "proposals.md"), "w").write("No changes.")
calls.clear()
check("no proposals -> comment only",
      p.main([d2, T], fake()) == 0
      and [c[1] for c in calls] == ["say"]
      and "None today." in open(calls[0][4]).read())

# #325: scorecard OVER lines -> Queued cards, no ask; in comment
d4 = os.path.join(t, "2026-12-15"); os.makedirs(d4)
for n in ("facts.md", "patterns.md"):
    open(os.path.join(d4, n), "w").write("x")
open(os.path.join(d4, "proposals.md"), "w").write("## 1. Gamma\n\ng")
open(os.path.join(d4, "scorecard.md"), "w").write(
    "## Manager scorecard (24 h)\n\n- ok: no open worker PR\n"
    "- OVER: workers idle 42 min; limit 30\n"
    "- OVER: longest secretary item wait 90 min, item 7; limit 60\n")
calls.clear()
check("#325 scorecard: rc 0", p.main([d4, T], fake()) == 0)
adds = [c for c in calls if c[1] == "add"]
check("#325 one Queued card per OVER line, proposal first",
      [(c[2], c[3]) for c in adds] == [
          ("Queued", "Reflection: Gamma"),
          ("Queued", "Reflection: scorecard: workers idle 42 min;"
           " limit 30"),
          ("Queued", "Reflection: scorecard: longest secretary item"
           " wait 90 min, item 7; limit 60")])
check("#325 scorecard card: no ask, has the line",
      "ask:" not in adds[1][4] and "idle 42 min" in adds[1][4])
body = open([c for c in calls if c[1] == "say"][0][4]).read()
check("#325 comment has scorecard and its cards",
      "## Manager scorecard" in body and "- ok: no open worker PR"
      in body and "Reflection" not in body
      and body.count("scorecard: ") == 2)
os.remove(os.path.join(d4, "posted"))
calls.clear()
check("#325 retry: no duplicate scorecard cards",
      p.main([d4, T], fake()) == 0
      and not [c for c in calls if c[1] == "add"])

d3 = os.path.join(t, "2026-12-14"); os.makedirs(d3)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(d3, n), "w").write("## 1. X\n\ny")
check("#2098 board fails -> comment still posted, rc 0",
      p.main([d3, T], fake(fail_board=True)) == 0)

# #786: say refused for an open ask: repost once with its marker
d5 = os.path.join(t, "2026-12-16"); os.makedirs(d5)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(d5, n), "w").write("No changes.")
def hide(other=False, marker=True, outbox=False):
    seen = []
    def runner(cmd, **kw):
        calls.append(cmd)
        if len(cmd) > 2 and cmd[1] == "open-ask":
            return types.SimpleNamespace(returncode=0, stderr="",
                stdout="<!-- ask: ok|problem -->\n" if outbox else "")
        if cmd[0] == "gh":
            if outbox:  # gh finds nothing (the ask is not relayed yet)
                return types.SimpleNamespace(returncode=0, stderr="",
                    stdout='{"comments":[{"body":"old"}]}')
            body = "How to test\n<!-- ask: ok|problem -->" if marker else "x"
            return types.SimpleNamespace(returncode=0, stderr="",
                stdout='{"comments":[{"body":"old"},{"body":%s}]}'
                % __import__("json").dumps(body))
        if cmd[1] == "say":
            seen.append(open(cmd[4]).read())
            if len(seen) == 1 or other:
                return types.SimpleNamespace(returncode=2, stdout="",
                    stderr="refused: would hide the open question on o/r#9"
                    if not other else "refused: something else")
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    runner.seen = seen
    return runner
calls.clear(); rn = hide()
check("#786 refused once for open ask -> posted on 2nd try",
      p.main([d5, T], rn) == 0 and len(rn.seen) == 2
      and os.path.exists(os.path.join(d5, "posted")))
check("#786 2nd try: marker repeated as last line, 1st had none",
      rn.seen[1].rstrip().splitlines()[-1] == "<!-- ask: ok|problem -->"
      and "<!-- ask:" not in rn.seen[0])
d6 = os.path.join(t, "2026-12-17"); os.makedirs(d6)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(d6, n), "w").write("No changes.")
calls.clear(); rn = hide(other=True)
check("#786 other refusal: no retry, alert, exit 2",
      p.main([d6, T], rn) == 2 and len(rn.seen) == 1
      and [c for c in calls if c[1] == "add-local"])
calls.clear(); rn = hide(marker=False)
check("#786 refused but no marker found: alert, exit 2",
      p.main([d6, T], rn) == 2 and len(rn.seen) == 1)
# #850: gh has no marker, the outbox has one: retry with it, exit 0
d7 = os.path.join(t, "2026-12-18"); os.makedirs(d7)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(d7, n), "w").write("No changes.")
calls.clear(); rn = hide(outbox=True)
check("#850 marker only in the outbox -> retry with it, exit 0",
      p.main([d7, T], rn) == 0 and len(rn.seen) == 2
      and rn.seen[1].rstrip().splitlines()[-1] == "<!-- ask: ok|problem -->"
      and os.path.exists(os.path.join(d7, "posted")))
check("#850 asked the secretary outbox first",
      [c for c in calls if len(c) > 2 and c[1] == "open-ask"])

# #2089: a fake secretary that runs the real claim gate on the comment
sys.path.insert(0, os.path.join(d, "..", "..", "..", "tools"))
import claim_gate
def gate_runner(seen, bad=None):
    def runner(cmd, **kw):
        if cmd[1] == "say":
            if bad and not seen:  # a stale entry the gate cannot find
                open(cmd[4], "a").write(bad)
            text = open(cmd[4]).read()
            seen.append(text)
            probs = claim_gate.check(text, "secretary say")
            if probs:
                return types.SimpleNamespace(returncode=2, stdout="",
                    stderr="refused by the evidence gate (#1607):\n  - "
                    + "\n  - ".join(probs))
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    return runner
d8 = os.path.join(t, "2026-12-22"); os.makedirs(d8)
open(os.path.join(d8, "facts.md"), "w").write("All 12 tests passed. Done.")
open(os.path.join(d8, "patterns.md"), "w").write(
    "See `scorecard.md` line 8 and `ask-answers.txt` lines 1-9.")
open(os.path.join(d8, "proposals.md"), "w").write("No changes.")
open(os.path.join(d8, "scorecard.md"), "w").write("- ok: x")
open(os.path.join(d8, "ask-answers.txt"), "w").write("a")
open(os.path.join(d8, "unrelated.txt"), "w").write("z")
seen = []
check("#2089 real gate passes with the Evidence part",
      p.main([d8, T], gate_runner(seen)) == 0 and len(seen) == 1)
check("#2089/#2127 one Evidence entry naming facts, scorecard, ask-answers",
      "1. /" in seen[0] and "2. " not in seen[0]
      and "`scorecard.md`" in seen[0] and "`ask-answers.txt`" in seen[0]
      and "unrelated" not in seen[0])
kept = [l.split(". ", 1)[1] for l in seen[0].splitlines() if l[:2] == "1."]
check("#2089 kept bundle exists, holds the fact text",
      len(kept) == 1 and os.path.isabs(kept[0]) and os.path.isfile(kept[0])
      and "All 12 tests" in open(kept[0]).read()
      and "- ok: x" in open(kept[0]).read())
check("#2089 gate refuses the same comment without the Evidence part",
      claim_gate.check(seen[0].split("\nEvidence 1 is one kept")[0],
                       "secretary say") != [])
# a stale entry: dropped, comment posted, alert lists it
d9 = os.path.join(t, "2026-12-23"); os.makedirs(d9)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(d9, n), "w").write("Done. 3 tests passed.")
seen, al = [], []
inner = gate_runner(seen, bad="9. /nonexistent/kept.txt\n")
def runner2(cmd, **kw):
    if cmd[1] == "add-local":
        al.append(cmd)
    return inner(cmd, **kw)
check("#2089 bad evidence line: 2nd say without it, rc 0, alert lists it",
      p.main([d9, T], runner2) == 0 and len(seen) == 2
      and "/nonexistent" in seen[0] and "/nonexistent" not in seen[1]
      and len(al) == 1 and "/nonexistent/kept.txt" in al[0][4])
# #3643: the gate says "drop the words after A (found 'B')": drop B only
d11 = os.path.join(t, "2026-12-29"); os.makedirs(d11)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(d11, n), "w").write("No changes.")
seen11 = []
def found_runner(cmd, **kw):
    if cmd[1] != "say":
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    if not seen11:
        open(cmd[4], "a").write("\n7. /ok/a.txt\n8. /bad/b.txt\n")
    seen11.append(open(cmd[4]).read())
    if len(seen11) == 1:
        return types.SimpleNamespace(returncode=2, stdout="", stderr=
            "refused by the evidence gate (#1607):\n  - drop the words "
            "after /ok/a.txt (found '/bad/b.txt')")
    return types.SimpleNamespace(returncode=0, stdout="", stderr="")
check("#3643 gate 'found B': only B dropped, A kept",
      p.main([d11, T], found_runner) == 0 and len(seen11) == 2
      and "/bad/b.txt" not in seen11[1] and "/ok/a.txt" in seen11[1])
# #2120: gate doubts a claim ("evidence says no"): keep every Evidence
# entry, post facts only, alert, rc 0
d10 = os.path.join(t, "2026-12-24"); os.makedirs(d10)
open(os.path.join(d10, "facts.md"), "w").write(
    "Verify 29.2 hours median (28 cards)\n")
for n in ("patterns.md", "proposals.md"):
    open(os.path.join(d10, n), "w").write("Prose that is doubted.")
say10, al10 = [], []
def doubt(cmd, **kw):
    if cmd[1] == "add-local":
        al10.append(cmd)
    if cmd[1] == "say":
        txt = open(cmd[4]).read(); say10.append(txt)
        ev = [l.split(". ", 1)[1] for l in txt.splitlines()
              if l[:2] == "1."][0]
        if "Facts only" not in txt:
            return types.SimpleNamespace(returncode=2, stdout="",
                stderr="refused by the evidence gate (#1607):\n  - "
                f"evidence says no: X ({ev})")
    return types.SimpleNamespace(returncode=0, stdout="", stderr="")
check("#2120 doubted claim: facts-only fallback, rc 0, alert",
      p.main([d10, T], doubt) == 0 and len(say10) == 2
      and "1. /" in say10[0] and "1. /" in say10[1]
      and "Verify 29.2 hours median (28 cards) (evidence 1)" in say10[1]
      and "Prose that is doubted" not in say10[1]
      and any("facts only" in a[3] and "evidence says no" in a[4]
              for a in al10)
      and os.path.exists(os.path.join(d10, "posted")))
# #2132: the facts-only fallback is refused for an open ask: it
# repeats the marker and says once more, like say_part (#786)
d11 = os.path.join(t, "2026-12-25"); os.makedirs(d11)
open(os.path.join(d11, "facts.md"), "w").write("Fact A\n")
for n in ("patterns.md", "proposals.md"):
    open(os.path.join(d11, n), "w").write("Prose that is doubted.")
say11 = []
def doubt_ask(cmd, **kw):
    if len(cmd) > 2 and cmd[1] == "open-ask":
        return types.SimpleNamespace(returncode=0, stderr="",
            stdout="<!-- ask: ok|problem -->\n")
    if cmd[1] == "say":
        txt = open(cmd[4]).read(); say11.append(txt)
        if "Facts only" not in txt:
            return types.SimpleNamespace(returncode=2, stdout="",
                stderr="refused by the evidence gate (#1607):\n  - "
                "evidence says unclear: X")
        if "<!-- ask:" not in txt:
            return types.SimpleNamespace(returncode=2, stdout="",
                stderr="secretary: refused: would hide the\n"
                "open question on o/r#9")
    return types.SimpleNamespace(returncode=0, stdout="", stderr="")
check("#2132 fallback refused for open ask -> marker, 2nd say, rc 0",
      p.main([d11, T], doubt_ask) == 0 and len(say11) == 3
      and "<!-- ask:" not in say11[1]
      and say11[2].rstrip().splitlines()[-1]
      == "<!-- ask: ok|problem -->"
      and os.path.exists(os.path.join(d11, "posted")))
# a malformed-entry refusal still drops only that entry
# #2098: twin refusal and other board errors do not stop the post
def mixed(kind):
    n = [500]; sent = []
    def runner(cmd, **kw):
        if cmd[1] == "add":
            if cmd[3].endswith("Alpha"):
                msg = ("board: #77 looks like a twin: x" if kind ==
                       "twin" else "board: boom")
                return types.SimpleNamespace(returncode=1, stdout="",
                                             stderr=msg)
            n[0] += 1
            return types.SimpleNamespace(returncode=0,
                stdout=f"board: #{n[0]} {cmd[3]}\n", stderr="")
        if cmd[1] == "say":
            sent.append(open(cmd[4]).read())
        elif cmd[1] == "add-local":
            sent.append("ALERT " + cmd[4])
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    return runner, sent
for kind in ("twin", "err"):
    dd = os.path.join(t, "2026-12-3" + ("1" if kind == "twin" else "2"))
    os.makedirs(dd)
    for n in ("facts.md", "patterns.md"):
        open(os.path.join(dd, n), "w").write("Done.")
    open(os.path.join(dd, "proposals.md"), "w").write(
        open(os.path.join(day, "proposals.md")).read())
    rn, sent = mixed(kind)
    check(f"#2098 {kind}: rc 0, comment posted",
          p.main([dd, T], rn) == 0
          and any("Daily reflection" in x for x in sent))
    com = [x for x in sent if x.startswith("# Daily")][0]
    if kind == "twin":
        check("#2098 twin listed as already filed, no alert",
              "- #77 Alpha (already filed)" in com
              and "- #501 Beta" in com and "Not filed" not in com
              and not any(x.startswith("ALERT") for x in sent))
        check("#2098 cards.txt keeps it",
              "- #77 Alpha (already filed)" in
              open(os.path.join(dd, "cards.txt")).read())
        os.remove(os.path.join(dd, "posted"))
        rn, sent = mixed(kind)
        calls.clear()
        check("#2098 re-run files nothing twice",
              p.main([dd, T], lambda c, **k: (calls.append(c),
                                              rn(c, **k))[1]) == 0
              and not [c for c in calls if c[1] == "add"]
              and "- #77 Alpha (already filed)" in "".join(sent))
    else:
        check("#2098 other error: Not filed list + one alert",
              "Not filed:\n- Alpha: board: boom" in com
              and "- #501 Beta" in com
              and sum(x.startswith("ALERT") for x in sent) == 1)
        check("#2098 failed card not in cards.txt (re-run retries)",
              "Alpha" not in open(os.path.join(dd, "cards.txt")).read())
# #2112: a stub gate that refuses any reply over 15 claim lines
def claims_runner(sent, refuse_key=None):
    def runner(cmd, **kw):
        if cmd[1] == "say":
            text = open(cmd[4]).read()
            n = sum(1 for l in text.splitlines() if l.startswith("- C"))
            key = os.path.basename(cmd[4])
            if n > 15:
                return types.SimpleNamespace(returncode=2, stdout="",
                    stderr=f"refused: {n} claims, the limit is 15: "
                    "split the reply")
            if key == refuse_key:
                return types.SimpleNamespace(returncode=2, stdout="",
                    stderr="refused: something else")
            sent.append((key, text))
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    return runner
dc = os.path.join(t, "2026-12-40"); os.makedirs(dc)
open(os.path.join(dc, "facts.md"), "w").write(
    "\n\n".join(f"- C fact {i}" for i in range(19)))
open(os.path.join(dc, "patterns.md"), "w").write("- C pattern 1")
open(os.path.join(dc, "proposals.md"), "w").write("No changes.")
sent = []
check("#2112 19-claim day posts in parts, rc 0",
      p.main([dc, T], claims_runner(sent)) == 0 and len(sent) >= 2
      and os.path.exists(os.path.join(dc, "posted")))
allc = "".join(x for _, x in sent)
check("#2112 every claim posted once, each part has Evidence",
      all(allc.count(f"- C fact {i}\n") == 1 for i in range(19))
      and all("Evidence:" in x for _, x in sent)
      and "None today." in allc)
check("#2112 part log removed once done",
      not os.path.exists(os.path.join(dc, "parts-posted")))
dr = os.path.join(t, "2026-12-41"); os.makedirs(dr)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(dr, n), "w").write(open(os.path.join(dc, n)).read())
sent = []
check("#2112 part ab refused -> rc 2, not marked posted",
      p.main([dr, T], claims_runner(sent, "comment-ab.md")) == 2
      and not os.path.exists(os.path.join(dr, "posted")))
first = [k for k, _ in sent]
sent = []
check("#2112 re-run posts only the missing parts",
      p.main([dr, T], claims_runner(sent)) == 0
      and sent and not set(first) & {k for k, _ in sent}
      and "comment-ab.md" in [k for k, _ in sent]
      and os.path.exists(os.path.join(dr, "posted")))
# #2453: stray evidence numbers are rewritten; one facts list per day
import re as _re
def cites_gate(sent, refuse_prose=False, split_first=False):
    def runner(cmd, **kw):
        if cmd[1] != "say":
            return types.SimpleNamespace(returncode=0, stdout="", stderr="")
        text = open(cmd[4]).read()
        base = os.path.basename(cmd[4])
        sent.append((base, text))
        bad = [m for m in _re.findall(r"\(evidence (\d+)", text)
               if int(m) > 1]
        if bad:
            return types.SimpleNamespace(returncode=2, stdout="",
                stderr="refused by the evidence gate (#1607):\n  - "
                f"claim cites evidence {bad[0]}, not in the list")
        if split_first and base == "comment.md":
            return types.SimpleNamespace(returncode=2, stdout="",
                stderr="evidence gate: refused: 20 claims, split the reply")
        if refuse_prose and "Facts only" not in text:
            return types.SimpleNamespace(returncode=2, stdout="",
                stderr="refused by the evidence gate (#1607):\n  - "
                "evidence says no: X")
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    return runner
d53 = os.path.join(t, "2026-12-50"); os.makedirs(d53)
open(os.path.join(d53, "facts.md"), "w").write(
    "- Fact one is long enough here\n- Fact two is long enough here\n")
open(os.path.join(d53, "patterns.md"), "w").write(
    "Pattern A (evidence 3). Pattern B (evidence 6).")
open(os.path.join(d53, "proposals.md"), "w").write("No changes.")
sent53 = []
check("#2453 draft citing evidence 3 and 6 goes out citing 1 only",
      p.main([d53, T], cites_gate(sent53)) == 0 and sent53
      and not [m for _, x in sent53
               for m in _re.findall(r"\(evidence (\d+)", x) if m != "1"]
      and "Pattern A (evidence 1)" in sent53[0][1]
      and "Pattern B (evidence 1)" in sent53[0][1])
d54 = os.path.join(t, "2026-12-51"); os.makedirs(d54)
for n in ("facts.md", "patterns.md", "proposals.md"):
    open(os.path.join(d54, n), "w").write(open(os.path.join(d53, n)).read())
sent54 = []
check("#2453 two refused parts post one facts list",
      p.main([d54, T], cites_gate(sent54, True, True)) == 0
      and sum(x.count("- Fact one is long enough here") for b, x in sent54
              if "Facts only" in x) == 1
      and sum("Facts only" in x for _, x in sent54) == 2
      and os.path.exists(os.path.join(d54, "posted")))
# #4077: facts-only fallback posts chunks under the claim limit
def chunk_day(name, n):
    dd = os.path.join(t, name); os.makedirs(dd)
    open(os.path.join(dd, "facts.md"), "w").write(
        "".join(f"- Fact number {i:02d} is long enough here\n"
                for i in range(n)))
    open(os.path.join(dd, "patterns.md"), "w").write("Pattern A.")
    open(os.path.join(dd, "proposals.md"), "w").write("No changes.")
    return dd
def chunk_runner(sent, fail_on=None):
    inner = cites_gate(sent, True)
    def runner(cmd, **kw):
        if cmd[1] == "say" and fail_on and fail_on[0] and \
                "facts part 2 of" in open(cmd[4]).read():
            fail_on[0] -= 1
            return types.SimpleNamespace(returncode=2, stdout="",
                stderr="evidence gate: refused: boom")
        if cmd[1] == "add-local":
            sent.append(("ALERT", cmd[3]))
            return types.SimpleNamespace(returncode=0, stdout="", stderr="")
        return inner(cmd, **kw)
    return runner
limit = p.claim_limit()
import warnings
with warnings.catch_warnings():
    warnings.simplefilter("error")
    try:
        warned = p.claim_limit() != limit
    except DeprecationWarning:
        warned = True
check("#4085 claim_limit reads MAX_CLAIMS without a deprecation warning",
      limit == 15 and not warned)
d30 = chunk_day("2026-12-60", 30)
s30 = []
rc30 = p.main([d30, T], chunk_runner(s30))
fx30 = [x for b, x in s30 if "Facts only" in x]
check("#4077 30 lines: chunks of at most the claim limit, each line once, "
      "one facts-only alert, no refused-post alert",
      rc30 == 0 and len(fx30) == 3
      and all(x.count("(evidence 1)") <= limit for x in fx30)
      and all(sum(x.count(f"Fact number {i:02d} ") for x in fx30) == 1
              for i in range(30))
      and "facts part 2 of 3" in fx30[1]
      and [x for b, x in s30 if b == "ALERT"]
      == ["daily reflection 2026-12-60: posted facts only"]
      and os.path.exists(os.path.join(d30, "posted")))
d10 = chunk_day("2026-12-61", 10)
s10 = []
check("#4077 10 lines: one facts post",
      p.main([d10, T], chunk_runner(s10)) == 0
      and sum("Facts only" in x for _, x in s10) == 1)
d31 = chunk_day("2026-12-62", 30)
s31 = []
fo = [1]
rc = p.main([d31, T], chunk_runner(s31, fo))
check("#4077 refused chunk 2: rc non-zero, not posted",
      rc != 0 and not os.path.exists(os.path.join(d31, "posted")))
s31b = []
rc = p.main([d31, T], chunk_runner(s31b, fo))
fx = [x for b, x in s31b if "Facts only" in x]
check("#4077 re-run posts only the chunks left",
      rc == 0 and len(fx) == 2 and "facts part 2 of 3" in fx[0])
# #2127 tests: the real check-claims refusal lines (card #2127)
import importlib.machinery
cc = importlib.machinery.SourceFileLoader("cc", os.path.join(
    d, "..", "..", "..", "tools", "check-claims")).load_module()
def mkday(name, facts="The watchdog raised 57 alarms today.\n"):
    dd = os.path.join(t, name); os.makedirs(dd)
    open(os.path.join(dd, "facts.md"), "w").write(facts)
    for n in ("patterns.md", "proposals.md"):
        open(os.path.join(dd, n), "w").write("Prose that is doubted.")
    return dd
def doubter(says, als, fb_err=None):
    def runner(cmd, **kw):
        if cmd[1] == "add-local":
            als.append(cmd)
        if cmd[1] == "say":
            txt = open(cmd[4]).read(); says.append(txt)
            ev = [l.split(". ", 1)[1] for l in txt.splitlines()
                  if l[:2] == "1."]
            if "Facts only" not in txt:
                return types.SimpleNamespace(returncode=2, stdout="",
                    stderr="refused by the evidence gate (#1607):\n  - "
                    "check-claims refused: refused: evidence says no: The "
                    f"watchdog raised 57 alarms. ({ev[0] if ev else '-'})")
            if fb_err:
                return types.SimpleNamespace(returncode=2, stdout="",
                                             stderr=fb_err)
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    return runner
# bug 1: a doubted entry (real line format) is kept, not dropped
s1, a1 = [], []
dd = mkday("2027-01-01")
check("#2127 bug 1: doubted entry kept (no 2nd prose say, no removal)",
      p.main([dd, T], doubter(s1, a1)) == 0
      and len([x for x in s1 if "Facts only" not in x]) == 1
      and not any("evidence lines removed" in a[3] for a in a1))
# bug 2: the fallback intro line is a whole-line copy of its evidence
fb = s1[-1]
ev = open([l.split(". ", 1)[1] for l in fb.splitlines()
           if l[:2] == "1."][0]).read()
intro = [l for l in fb.splitlines() if l.startswith("Facts only")][0]
check("#2127 bug 2: fallback intro line passes check-claims whole-line",
      cc.whole_line_copy(intro, ev, fb)
      and "evidence says no: The watchdog" in ev
      and all(cc.whole_line_copy(l, ev, fb)
              for l in fb.splitlines() if l.startswith("- ")))
# bug 3: fallback refused -> rc 2, alert names both reasons
s3, a3 = [], []
dd = mkday("2027-01-02")
check("#2127 bug 3: fallback refusal reason in the alert, rc 2",
      p.main([dd, T], doubter(s3, a3, "refused: FALLBACK-WHY")) == 2
      and any("FALLBACK-WHY" in a[4] and "evidence says no" in a[4]
              for a in a3))
# bug 4: the bundle holds scorecard and cost, though unnamed
dd = mkday("c4/2026-12-12")
open(os.path.join(t, "c4", "costs.log"), "w").write(
    "2026-12-12 05:00:00 sonnet 0.7 opus 0.9\n")
open(os.path.join(dd, "scorecard.md"), "w").write("- OVER: 9 of 5")
k = p.keep_facts(dd, "2026-12-12", "no file named here")
bt = open(k[0][1]).read() if k else ""
check("#2127 bug 4: one bundle with facts, scorecard and cost",
      len(k) == 1 and "57 alarms" in bt and "- OVER: 9 of 5" in bt
      and "sonnet 0.7 opus 0.9" in bt
      and "`scorecard.md`" in k[0][0])
# #2406: the facts-only fallback is whole-line copies the gate proves
# with no model: no code fence line, each bullet 20+ chars
import importlib.machinery as im
cc = im.SourceFileLoader("cc", os.path.join(
    d, "..", "..", "..", "tools", "check-claims")).load_module()
fs = importlib.util.spec_from_file_location(
    "cf", os.path.join(d, "collect-issue-facts.py"))
cf = importlib.util.module_from_spec(fs); fs.loader.exec_module(cf)
def node(n, lab, st, cr, evs=()):
    return {"number": n, "title": "t", "state": st, "createdAt": cr,
            "closedAt": None, "labels": {"nodes": [{"name": x} for x in lab]},
            "timelineItems": {"nodes": list(evs)}}
mv = {"__typename": "ProjectV2ItemStatusChangedEvent",
      "createdAt": "2026-12-12T02:00:00Z", "previousStatus": "Queued",
      "status": "Now"}
real = cf.markdown(cf.facts(
    [node(1, ["ux"], "OPEN", "2026-12-12T00:00:00Z", [mv]),
     node(2, [], "OPEN", "2026-12-12T00:00:00Z")],
    cf.datetime.datetime(2026, 12, 12, 12, tzinfo=cf.datetime.timezone.utc)))
old = ("Facts, last 1 day(s)\n```text\ntype      open  new  closed\n"
       "ux           1    1       0\n```\nReopened: none\n")
for nm, txt in (("real", real), ("old fenced", old)):
    d12 = os.path.join(t, "f" + nm.split()[0]); dd12 = os.path.join(d12, "2026-12-26")
    os.makedirs(dd12)
    open(os.path.join(dd12, "facts.md"), "w").write(txt)
    for n in ("patterns.md", "proposals.md"):
        open(os.path.join(dd12, n), "w").write("Prose that is doubted.")
    body12 = []
    def doubt12(cmd, **kw):
        if cmd[1] == "say":
            tx = open(cmd[4]).read()
            if "Facts only" not in tx:
                return types.SimpleNamespace(returncode=2, stdout="",
                    stderr="refused by the evidence gate (#1607):\n  - x")
            body12.append(tx)
        return types.SimpleNamespace(returncode=0, stdout="", stderr="")
    rc12 = p.main([dd12, T], doubt12)
    tx = body12[0] if body12 else ""
    ev12 = open([l.split(". ", 1)[1] for l in tx.splitlines()
                 if l[:2] == "1."][0]).read() if tx else ""
    bl = [l for l in tx.splitlines() if l.startswith("- ")]
    texts = [cc.LINE_TAG.sub("", l[2:]).strip() for l in bl]
    check(f"#2406 {nm} facts: fallback bullets all whole-line copies",
          rc12 == 0 and len(bl) >= 3
          and not any(x.startswith("```") for x in texts)
          and (nm != "real" or (all(len(x) >= 20 for x in texts)
               and all(cc.whole_line_copy(x, ev12, tx) for x in texts))))
# #3478: a same-metric note cites its card; a Not filed reason is
# the first stderr line, never a tail cut mid-path
import json as js
def mk3478(name, prop, score):
    dd = os.path.join(t, name); os.makedirs(dd)
    for n in ("facts.md", "patterns.md"):
        open(os.path.join(dd, n), "w").write("x")
    open(os.path.join(dd, "proposals.md"), "w").write(prop)
    if score:
        open(os.path.join(dd, "scorecard.md"), "w").write(score)
    return dd
said = {}
def same_metric(cmd, **kw):
    if cmd[1] == "cards-json":
        return types.SimpleNamespace(returncode=0, stderr="",
            stdout=js.dumps([{"number": 812, "state": "OPEN",
                "title": "Reflection: scorecard: workers idle 5 min"}]))
    if cmd[1] == "say":
        said[cmd[2]] = open(cmd[4]).read()
    return types.SimpleNamespace(returncode=0, stdout="", stderr="")
dd = mk3478("2027-02-01", "intro only",
            "- OVER: workers idle 42 min; limit 30\n")
rc = p.main([dd, T], same_metric)
note = said.get("o/r#812", "")
ev = note.rpartition("\nEvidence:\n")[2]
check("#3478 same-metric note on #812 has an Evidence entry o/r#812",
      rc == 0 and "\n2. o/r#812\n" in "\n" + ev
      and ev.startswith("1. "))
long = ("/home/u/state/kept-output/" + "a" * 150 + ".txt")
def bad_board(cmd, **kw):
    if cmd[1] == "add":
        return types.SimpleNamespace(returncode=1, stdout="",
            stderr="board: refused: too long\nsee " + long + "\n")
    if cmd[1] == "say":
        said["main"] = open(cmd[4]).read()
    return types.SimpleNamespace(returncode=0, stdout="", stderr="")
dd = mk3478("2027-02-02", "## 1. Delta\n\nd", "")
rc = p.main([dd, T], bad_board)
com = said.get("main", "")
check("#3478 Not filed holds the first stderr line, no partial path",
      rc == 0 and "Not filed:\n- Delta: board: refused: too long\n"
      in com + "\n" and "aaaa" not in com)
# #4333: rca cite rewrite (day copy line must equal main's line)
rf = "receptionist-one-route-per-reply.md"
mainp = os.path.join(p.ROOT, "wiki", "rca", rf)
ml = open(mainp, encoding="utf-8").read().split("\n")
dd = os.path.join(t, "rcaday")
os.makedirs(os.path.join(dd, "rca"))
good = "\n".join(ml)
open(os.path.join(dd, "rca", rf), "w").write(good)
cite = f"(evidence 1: rca/{rf} line 1)"
out = p.rewrite_rca_cites(dd, "x " + cite)
check("#4333 matching rca line -> wiki/rca/F:L",
      out == f"x (evidence 1: wiki/rca/{rf}:1)")
check("#4333 rewritten cite is found by wiki_cites",
      p.wiki_cites(out) == [(f"wiki/rca/{rf}:1",) * 2])
open(os.path.join(dd, "rca", rf), "w").write("changed\n" + "\n".join(ml[1:]))
check("#4333 paraphrased/changed line stays as written",
      p.rewrite_rca_cites(dd, cite) == cite)
check("#4333 missing day file stays as written",
      p.rewrite_rca_cites(dd, "(evidence 1: rca/none.md line 1)")
      == "(evidence 1: rca/none.md line 1)")
# #4333: end to end through main: the posted comment cites main
dd = mk3478("2027-02-03", "intro only", "")
os.makedirs(os.path.join(dd, "rca"))
open(os.path.join(dd, "rca", rf), "w").write(good)
open(os.path.join(dd, "patterns.md"), "w").write(
    f"Quote (evidence 1: rca/{rf} line 1)\n")
p.main([dd, T], same_metric)
com = said.get("o/r#9", "")
ev = com.rpartition("\nEvidence:\n")[2]
# #4340: the tag is then numbered: entry 2 (1 is the facts bundle).
check("#4333 posted comment tags entry 2 = wiki/rca/F:1",
      f"wiki/rca/{rf}:1 says: \"Quote\" (evidence 2)\n" in com
      and ev.splitlines()[1] == f"2. wiki/rca/{rf}:1"
      and f"wiki/rca/{rf}:1\n" in ev)
# #4340: the posted text through the real gate (tools/check-claims,
# fake model that lists the quote line and always answers "no"): an
# exact rca quote passes in code, a paraphrase is judged and refused.
import json as js2, subprocess as sp
# RCA 0094 line 10 states a result ("#4101 tests"): the gate's
# trigger fires, so the hook really runs.
gf = "0094-daily-reflection-rca-cites.md"
gl = open(os.path.join(p.ROOT, "wiki", "rca", gf),
          encoding="utf-8").read().split("\n")
ml1 = gl[9]
fake_py = os.path.join(t, "fake_model.py")
open(fake_py, "w").write(
    "import json, os, sys\n"
    "s = sys.stdin.read()\n"
    "if 'list the factual claims' in s:\n"
    "    print(open(os.environ['FAKE_LIST']).read()); sys.exit(0)\n"
    "print(json.dumps({'verdict': 'no'}))\n")
def gate_run(name, prose):
    dg = mk3478(name, "intro only", "")
    os.makedirs(os.path.join(dg, "rca"))
    open(os.path.join(dg, "rca", gf), "w").write("\n".join(gl))
    open(os.path.join(dg, "patterns.md"), "w").write(
        f"{prose} (evidence 1: rca/{gf} line 10)\n")
    said.clear()
    p.main([dg, T], same_metric)
    com = said.get("o/r#9", "")
    q = next((x for x in com.splitlines() if "(evidence 2)" in x),
             "")
    lf = os.path.join(t, name + ".list")
    open(lf, "w").write(js2.dumps({"claims": [{"claim": "c", "quote": q,
        "evidence": f"wiki/rca/{gf}:10"}]}))
    env = dict(os.environ, FAKE_LIST=lf, PAIN_CMD="true",
               CHECK_CLAIMS_MODEL=f"python3 -I {fake_py}",
               CHECK_CLAIMS_STATE=os.path.join(t, "ccst"),
               CHECK_CLAIMS_TIMEOUT="4",
               CLAIM_GATE_HOOK=os.path.join(p.ROOT, "tools", "check-claims"))
    old = dict(os.environ); os.environ.update(env)
    try:
        return q, p.claim_gate.check(com, "secretary say")
    finally:
        os.environ.clear(); os.environ.update(old)
q, probs = gate_run("2027-02-04", ml1)
check("#4340 exact rca quote: the real gate allows it",
      f"says: \"{ml1}\" (evidence 2)" in q
      and p.claim_gate.TRIGGERS.search(q)
      and probs == [])
q, probs = gate_run("2027-02-05", "The 4101 tests wrote the wiki form by hand")
check("#4340 paraphrased quote: the real gate refuses it",
      q and probs and "check-claims refused" in probs[0])
sys.exit(1 if fails else 0)
EOF
