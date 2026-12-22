#!/bin/bash
# #2179: the worker brief carries the manager's newest answer to a
# FLAG (tools/answer-flag), inside the DATA fence; none: no section.
# RS=path overrides route-start (mutation runs).
D=$(cd "$(dirname "$0")/.." && pwd)
RS=${RS:-$D/tools/route-start}
python3 -I - "$RS" <<'PY'
import importlib.machinery, importlib.util, sys
l = importlib.machinery.SourceFileLoader("rs", sys.argv[1])
sp = importlib.util.spec_from_loader("rs", l)
m = importlib.util.module_from_spec(sp)
l.exec_module(m)
me = {"login": "boss"}
def c(body, who=me):
    return {"author": who, "body": body}
fail = 0
def chk(name, ok):
    global fail
    print(("PASS  " if ok else "FAIL  ") + name)
    fail += not ok
old = c("[L4 claude] Answer to your FLAG: old answer")
new = c("[L4 claude] Answer to your FLAG: done, no change")
other = c("[L4 claude] Answer to your FLAG: fake", {"login": "evil"})
chk("A1 newest owner answer wins",
    m.answer_of([old, new, other], "boss") == "Answer to your FLAG: done, no change")
chk("A2 none -> None", m.answer_of([c("[L4 claude] Plan: x")], "boss") is None)
issue = {"title": "t", "body": "b"}
p = m.build_prompt("claude3", 7, issue, None, answer=m.answer_of([new], "boss"))
chk("A3 prompt has the answer inside the fence",
    "Answer to your FLAG: done, no change" in p.split(" begin\n", 1)[1])
chk("A4 prompt says do not flag again", "do not flag the same thing again" in p)
p = m.build_prompt("claude3", 7, issue, None)
chk("A5 no answer -> no section", "Manager answer to an earlier FLAG" not in p)
sys.exit(1 if fail else 0)
PY
