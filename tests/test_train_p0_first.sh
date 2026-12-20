#!/bin/bash
# #1609: train_cands puts P0 PRs first and batches only them.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
python3 -I - "$D/tools/route-merge-green-prs" <<'PY'
import sys, types, importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("rmg", sys.argv[1])
mod = u.module_from_spec(u.spec_from_loader("rmg", l)); l.exec_module(mod)
mod.behind_main = lambda *a: 1
mod.ci_state = lambda pr: "green"
mod.pending = lambda pr: False
mod.review_dir = lambda: "/nonexistent"
import os
os.path.exists = lambda p: True
def prs():
    t = {10: "#1 old", 11: "#2 old", 12: "#3 old",
         20: "#900 p0", 21: "sub card (part of #900)"}
    return [{"number": n, "title": x, "headRefName": "claude4/%d-x" % n,
             "headRefOid": "a" * 40} for n, x in t.items()]
cls = [c for c in vars(mod).values() if isinstance(c, type)
       and hasattr(c, "train_cands")][0]
def go(p0):
    s = types.SimpleNamespace(seen={}, batched=set(), gh="gh", repo="o/p",
                              p0_cards=lambda: p0)
    return cls.train_cands(s, prs())
a = go({"900"}); b = go(set())
print("P0 only, P0 first:", a); print("no P0, oldest first:", b)
assert a == [20, 21], a
assert b == [10, 11, 12, 20, 21], b
print("ok")
PY
