#!/usr/bin/env python3
"""test_wait_held.py: lib/wait_held.py without a browser (#867).
A stub page whose route handler fires only after N waits stands in for
a busy server: the request reaches the handler late.
Run: python3 -I test_wait_held.py  (PASS/FAIL, "failed N")
"""
import os, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, "lib"))
from wait_held import wait_held  # noqa: E402
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


class Late:
    """the handler appends to held on the Nth wait_for_timeout"""
    def __init__(self, held, after):
        self.held, self.after, self.waits = held, after, 0

    def wait_for_timeout(self, ms):
        self.waits += 1
        if self.waits == self.after:
            self.held.append("req")


h = []
p = Late(h, 7)
check("late request: returns True", wait_held(p, h) is True)
check("late request: waited 7 steps, not more", p.waits == 7)
check("late request: pop works", h.pop() == "req")

h = ["req"]
p = Late(h, 99)
check("already there: no wait", wait_held(p, h) is True and p.waits == 0)

h = []
p = Late(h, 10 ** 6)
check("never arrives: False after tries", wait_held(p, h, tries=5) is False and p.waits == 5)
# wiring: every held.pop() in take-screenshots.py is preceded by wait_held
import re
src = open(os.path.join(H, "take-screenshots.py")).read().split("\n")
for i, ln in enumerate(src):
    if "held.pop()" in ln and "held2" not in ln and "held.pop().fulfill(status=429" not in ln \
            and "held.pop().fulfill(status=202" not in ln:
        check("held.pop() at line %d has wait_held just above" % (i + 1),
              "wait_held(page, held)" in src[i - 1])
print("failed %d" % fails)
sys.exit(1 if fails else 0)
