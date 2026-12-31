#!/usr/bin/env python3
"""test_split_tree.py (#2080): split_tree.tree lists sub-cards in tree
order and depth; the app shows them on the parent card at phone width
(static checks: runs anywhere). Usage: python3 -I THIS_FILE"""
import os, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, ".."))
import split_tree
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


LINES = ["#10 [Now] Big job {claude2}",
         "#11 [Queued] Part A (part of #10) {worker-ok}",
         "#13 [Done] Part B (part of #10)",
         "#12 [Verify] Piece of A (part of #11)",
         "#14 [Queued] Other card",
         "#15 [Queued] Loop (part of #15)"]
t = split_tree.tree(LINES, 10)
check("order: A, its child, then B", [x["n"] for x in t] == [11, 12, 13], t)
check("depth 1,2,1", [x["depth"] for x in t] == [1, 2, 1], t)
check("column kept", [x["status"] for x in t] == ["Queued", "Verify", "Done"], t)
check("title has no part-of mark or tags", t[0]["title"] == "Part A", t)
check("no sub-cards: empty", split_tree.tree(LINES, 14) == [])
check("self loop ignored", split_tree.tree(LINES, 15) == [])
check("loop A<->B ends", len(split_tree.tree(["#1 [Queued] a (part of #2)", "#2 [Queued] b (part of #1)"], 1)) == 1)
src = open(os.path.join(here, "..", "serve-comms-app.py")).read()
check("details JSON carries subs", '"subs": split_tree.tree(' in src)
check("tree wraps text, no sideways scroll", "#subs .sub{display:block;overflow-wrap:anywhere" in src)
check("tree sits inside the #scr scroller",
      'C.parentNode.insertBefore(SB,C)' in src and '<div id="scr"><div id="comments">' in src)
check("border only on .subs (no strip on a plain card)", "#subs.subs{padding:.4em .6em;border-bottom" in src and "#subs{padding" not in src)
check("class set only when sub-cards", 'if(d.subs&&d.subs.length){SB.className="subs"' in src)
check("class reset per card (no stale strip)", 'SB.textContent="";SB.className="";' in src)
print("failed", len(fails))
sys.exit(1 if fails else 0)
