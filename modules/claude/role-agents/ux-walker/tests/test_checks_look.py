#!/usr/bin/env python3
"""Tests for ux-walker/checks_look.py and comms-app tests/lib/look.py (#1056).

Run: python3 -I THIS_FILE. Facts are plain dicts; the browser parts use
a stub page (no Playwright on the worker host; CI's take-screenshots
run uses lib/look.py for real).
"""
import copy
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import checks_look as C  # noqa: E402
import look  # noqa: E402  (checks_look put comms-app tests/lib on the path)

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


GOOD = {
    "contrast": [{"sel": "#send", "text": "Send", "fg": [255, 255, 255],
                  "bg": [46, 94, 52], "ratio": 7.6},
                 {"sel": "span.muted", "text": "2h ago", "ratio": 4.5}],
    "texts": [{"sel": "#title", "text": "Router is off"},
              {"sel": "li.card", "text": "Fix the P4 chip (route_x is a file)"}],
    "animating": [],
    "taps": [{"sel": "#send", "ms": 12}, {"sel": "#refresh", "ms": 100}],
    "console": [],
}


def rules(f):
    return sorted({v["rule"] for v in C.check(f)})


check("1 good page: no violation", C.check(GOOD) == [])

m = copy.deepcopy(GOOD)
m["contrast"][1]["ratio"] = 4.49
check("2 mutation: 4.49:1 -> contrast", rules(m) == ["contrast"])
v = C.check(m)
check("2b names the element", v[:1] and v[0]["element"] == "span.muted")
m["contrast"][1]["ratio"] = None
check("2c ratio unknown: skipped", rules(m) == [])

for i, (txt, rule) in enumerate([
        ("Router off (ROUTE_ENABLED)", "rawtoken"),
        ("Hello ${name}", "rawtoken"),
        ("{{count}} cards", "rawtoken"),
        ("Due undefined", "undefined"),
        ("NaN cards", "undefined"),
        ("[object Object]", "undefined")]):
    m = copy.deepcopy(GOOD)
    m["texts"][0]["text"] = txt
    check("3.%d %r -> %s" % (i, txt, rule), rules(m) == [rule])
m = copy.deepcopy(GOOD)
m["texts"][0]["text"] = "Undefined is a word here? no: undefinedness, NaNa"
check("3.9 no false hit inside other words", rules(m) == [])

m = copy.deepcopy(GOOD)
m["animating"] = [{"sel": "#list li.drop", "name": "drop"}]
check("4 animation under reduced motion -> motion", rules(m) == ["motion"])

m = copy.deepcopy(GOOD)
m["taps"][1]["ms"] = 101
check("5 tap 101 ms -> tap100", rules(m) == ["tap100"])
m["taps"][1]["ms"] = None
check("5b no change at all -> tap100", rules(m) == ["tap100"])

m = copy.deepcopy(GOOD)
m["console"] = ["console: TypeError at app.js:123:9", "console: TypeError at app.js:456:2"]
v = C.check(m)
check("6 console error -> console", rules(m) == ["console"])
check("6b same error, other line: one key", len(v) == 1)

check("7 facts missing: skipped", C.check({}) == [])
f = C.findings("list-390-dark", {"animating": [{"sel": "#sbar", "name": "dropbig"}]})
check("7b finding key", f and f[0]["key"] == "ux:list-390-dark:motion:#sbar")
check("7c kind rule, title <= 100", f[0]["kind"] == "rule" and len(f[0]["title"]) <= 100)


class StubPage:
    """Records calls; evaluate returns canned values."""

    def __init__(self, ms=40, fail_click=False):
        self.calls, self.ms, self.fail_click, self.handler = [], ms, fail_click, None

    def emulate_media(self, reduced_motion):
        self.calls.append("media:" + reduced_motion)

    def evaluate(self, js, *a):
        self.calls.append("eval")
        if js == "boom":
            raise RuntimeError("boom")
        if js == C.TAP_READ_JS:
            return self.ms
        if js == look.ANIMATING_JS:
            return [{"sel": "#x", "name": "spin"}]
        if js == C.TEXTS_JS:
            return [{"sel": "#t", "text": "ok"}]
        return None

    def route(self, pat, h):
        self.calls.append("route:" + pat)
        self.handler = h
        h(Route(self))  # one request arrives while held

    def unroute(self, pat):
        self.calls.append("unroute:" + pat)

    def click(self, sel):
        self.calls.append("click:" + sel)
        if self.fail_click:
            raise RuntimeError("covered")

    def wait_for_timeout(self, ms):
        self.calls.append("wait")


class Route:
    def __init__(self, p):
        self.p = p

    def continue_(self):
        self.p.calls.append("continue")


p = StubPage()
r = look.under_reduced_motion(p, look.ANIMATING_JS)
check("8 shared helper: reduce, read, restore",
      p.calls == ["media:reduce", "eval", "media:no-preference"] and r[0]["name"] == "spin")
p = StubPage()
try:
    look.under_reduced_motion(p, "boom")
except RuntimeError:
    pass
check("8b restored also when the read fails", p.calls[-1] == "media:no-preference")

p, f = StubPage(), {}
C.add_look_facts(p, f)
check("9 add_look_facts fills texts and animating",
      f["texts"][0]["text"] == "ok" and f["animating"][0]["sel"] == "#x")

p, f = StubPage(ms=40), {}
C.measure_tap(p, "#send", f, wait_ms=5)
check("10 measure_tap: held, tapped, released, recorded",
      f["taps"] == [{"sel": "#send", "ms": 40}]
      and p.calls.index("route:**/api/**") < p.calls.index("click:#send")
      < p.calls.index("unroute:**/api/**") < p.calls.index("continue"))
p, f = StubPage(fail_click=True), {}
try:
    C.measure_tap(p, "#gone", f, wait_ms=5)
except RuntimeError:
    pass
check("10b failed tap still releases held requests",
      "unroute:**/api/**" in p.calls and "continue" in p.calls)

ts = open(os.path.join(os.path.dirname(look.__file__), "..", "take-screenshots.py")).read()
check("11 CI uses the shared helper (no copy of it)",
      ts.count("under_reduced_motion(") >= 2
      and 'page.emulate_media(reduced_motion="reduce")' not in ts)

print("%d failed check(s)" % len(fails))
sys.exit(1 if fails else 0)
