#!/usr/bin/env python3
"""test_tap_explain.py: lib/tap_explain.py without a browser (#867).
A stub page stands in for Playwright: it runs the click, the
elementFromPoint script and the error message of the failure path,
which only a real FAIL would exercise otherwise.
Run: python3 -I test_tap_explain.py  (PASS/FAIL, "failed N")
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, "lib"))
import tap_explain  # noqa: E402
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


class Stub:
    def __init__(self, click_err=None, top="modal over #new 1,2,3,4"):
        self.calls, self.click_err, self.top = [], click_err, top

    def click(self, *a, **kw):
        self.calls.append(("click", a, kw))
        if self.click_err:
            raise self.click_err

    def evaluate(self, js, arg=None):
        self.calls.append(("evaluate", js, arg))
        return self.top


snaps = []
snap = lambda page, name: snaps.append(name)

# ok path: one click, default wait (no short timeout), no snapshot
p = Stub()
tap_explain.tap(p, "#new", "plus text1 phone", snap)
check("ok: one click, no timeout override",
      p.calls == [("click", ("#new",), {})] and not snaps)

# failure path: evaluate runs the cover script, snap, readable error
p = Stub(click_err=Exception("Timeout 30000ms exceeded " + "x" * 300))
try:
    tap_explain.tap(p, "#help", "issueq text2 small", snap)
    err = None
except RuntimeError as e:
    err = str(e)
check("fail: RuntimeError raised", err is not None)
err = err or ""
check("fail: names the check, selector and case",
      "#281 tap #help failed (issueq text2 small)" in err)
check("fail: names what sits on top", "modal over #new 1,2,3,4" in err)
check("fail: Playwright text cut to 120 chars",
      "Timeout 30000ms" in err and len(err) < 260)
check("fail: evaluate got the cover script and the selector",
      ("evaluate", tap_explain.WHO_IS_ON_TOP, "#help") in p.calls)
check("fail: screenshot taken", snaps == ["24-newform-close-281"])

# the cover script itself: has the pieces the message relies on
js = tap_explain.WHO_IS_ON_TOP
check("script: elementFromPoint at the button centre",
      "elementFromPoint(r.left+r.width/2,r.top+r.height/2)" in js)
check("script: reports a missing button", "'missing'" in js)

# static: the matrix goes through the helper, no bare click left
src = open(os.path.join(H, "take-screenshots.py")).read()
a = src.index("def newform_close_matrix")
m = src[a:src.index("\ndef ", a + 10)]
check("matrix: no bare click on #new, #help, #hfeed",
      not re.search(r'page\.click\("#(new|help|hfeed)"', m))
check("matrix: taps go through tap_explain",
      "tap_explain(page, sel, tag, snap_page)" in m)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
