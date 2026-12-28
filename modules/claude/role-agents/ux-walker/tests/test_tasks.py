#!/usr/bin/env python3
"""Tests for ux-walker/tasks.py (#3331). Run: python3 -I THIS_FILE.
A stub page stands in for the browser."""
import json
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import tasks as T  # noqa: E402

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name, flush=True)
    if not ok:
        fails.append(name)


class Page:
    def __init__(self):
        self.n = 0

    def click(self, *a, **k):
        self.n += 1


def tapper(n):
    def f(page, base):
        for _ in range(n):
            page.click("x")
    return f


def task(fn, mx):
    return {"name": "t", "goal": "g", "plan": "p", "expected": "e",
            "max_clicks": mx, "steps": [("s", fn)]}


def boom(page, base):
    raise T.flows.Missing("#nope")


class Clock:
    def __init__(self, d):
        self.t, self.d = 0.0, d

    def __call__(self):
        self.t += self.d
        return self.t


note, f = T.run_task(Page(), "b", task(tapper(1), 1))
check("ok task: no finding", f == [] and note["ok"] and note["clicks"] == 1)
check("note has plan expected actual",
      all(note.get(k) for k in ("plan", "expected", "actual")))
note, f = T.run_task(Page(), "b", task(tapper(3), 1))
check("too many taps: finding", [x["key"] for x in f] == ["ux:task-t:clicks"])
note, f = T.run_task(Page(), "b", task(boom, 1))
check("failed step: flow finding", f[0]["kind"] == "flow" and not note["ok"]
      and "failed" in note["actual"])
note, f = T.run_task(Page(), "b", task(tapper(0), 1), now=Clock(2.0))
check("slow step: finding", [x["key"] for x in f] == ["ux:task-t:slow"])
check("same seed, same taps",
      T.pick_taps(10, 7, "a") == T.pick_taps(10, 7, "a")
      and T.pick_taps(10, 7, "a") != T.pick_taps(10, 7, "b"))
check("no elements: no taps", T.pick_taps(5, 0, "a") == [])
with tempfile.TemporaryDirectory() as d:
    T.write_note(d, {"a": 1}); T.write_note(d, {"a": 2})
    lines = open(os.path.join(d, "notes.jsonl")).read().splitlines()
check("notes append one line per task", [json.loads(x)["a"] for x in lines] == [1, 2])
check("every task has a plan and expected",
      all(t["plan"] and t["expected"] and t["steps"] for t in T.TASKS))
sys.exit(1 if fails else 0)
