#!/usr/bin/env python3
"""Tests for ux-walker/flows.py (#1132). Run: python3 -I THIS_FILE.

A stub page stands in for the browser (no Playwright on the worker
host); the real walk runs with
  tools/check-comms-app-browser --run \\
    modules/claude/role-agents/ux-walker/flows.py DIR
"""
import json
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import flows as F  # noqa: E402

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name, flush=True)
    if not ok:
        fails.append(name)


class StubPage:
    """evaluate returns canned facts; `missing` lists selectors never visible."""

    def __init__(self, small=False, missing=()):
        self.small, self.missing, self.calls = small, set(missing), []

    def evaluate(self, js, *a):
        if js == F.SWIPE_JS:
            self.calls.append("swipe:%s" % (a[0],))
        if js == F.facts_mod.FACTS_JS:
            h = 30 if self.small else 48
            return {"url": "/", "view_w": 390, "view_h": 844, "doc_w": 390,
                    "boxes": [{"sel": "#b", "text": "b", "x": 0, "y": 0,
                               "w": 48, "h": h}],
                    "overflow": [], "contrast": []}
        if js == F.layout.LAYOUT_JS:
            return {"first_card_top": None, "clipped": []}
        if js == F.look.TEXTS_JS:
            return []
        if js == F.look.ANIMATING_JS:
            return []
        return None

    def emulate_media(self, reduced_motion):
        pass

    def wait_for_selector(self, sel, state=None, timeout=None):
        if sel in self.missing:
            raise TimeoutError(sel)

    def click(self, sel):
        self.calls.append("click:" + sel)

    def fill(self, sel, text):
        self.calls.append("fill:%s:%s" % (sel, text))

    def route(self, pat, fn):
        self.calls.append("route:" + pat)

    def unroute_all(self):
        self.calls.append("unroute_all")

    def goto(self, url, timeout=None):
        self.calls.append("goto:" + url)

    def wait_for_timeout(self, ms):
        pass

    def screenshot(self, path):
        open(path, "wb").write(b"png")


def step_ok(page, base):
    page.goto(base + "/")


def step_need(sel):
    def f(page, base):
        F.need(page, sel, ms=1)
    return f


def walk(page, flows, out):
    return F.walk(page, "http://x", out, flows, 390, "light", [])


# 1. a good walk: PNG and JSON per step, no findings
with tempfile.TemporaryDirectory() as d:
    r = walk(StubPage(), [("f", [("a", step_ok), ("b", step_ok)])], d)
    files = sorted(os.listdir(d))
    check("1 two steps -> 2 PNG + 2 JSON named VIEW-MODE-FLOW-STEP",
          files == ["390-light-f-a.json", "390-light-f-a.png",
                    "390-light-f-b.json", "390-light-f-b.png"])
    check("1b no findings on a clean page", r == [])

# 2. a missing element is a finding and ends the flow
with tempfile.TemporaryDirectory() as d:
    r = walk(StubPage(missing=["#nope"]),
             [("f", [("a", step_ok), ("b", step_need("#nope")),
                     ("c", step_ok)])], d)
    check("2 one finding, key ux:FLOW:missing:SEL",
          [x["key"] for x in r] == ["ux:f:missing:#nope"])
    check("2b finding has the kind and a short title",
          r[0]["kind"] == "rule" and len(r[0]["title"]) <= 100)
    check("2c flow stopped: step c not walked",
          not any(n.startswith("390-light-f-c") for n in os.listdir(d)))
    check("2d screenshot of the page where it failed",
          os.path.exists(os.path.join(d, "390-light-f-b-missing.png")))

# 3. a small tap target is found by the shared rule checks
with tempfile.TemporaryDirectory() as d:
    r = walk(StubPage(small=True), [("f", [("a", step_ok)])], d)
    check("3 30 px button -> tap44 finding keyed by flow-step, no view",
          any(x["key"].startswith("ux:f-a:tap44:") for x in r))
    r2 = F.walk(StubPage(small=True), "http://x", d, [("f", [("a", step_ok)])],
                375, "dark", [])
    check("3c same problem at 375 dark has the same key, dedupes to one",
          len(F.dedupe(r + r2)) == len(r) and len(r) > 0)
    facts = json.load(open(os.path.join(d, "390-light-f-a.json")))
    check("3b facts JSON saved with layout facts", "first_card_top" in facts)

# 4. a step that fails once is retried; a real error is raised
calls = []


def flaky(page, base):
    calls.append(1)
    if len(calls) == 1:
        raise RuntimeError("timing")


with tempfile.TemporaryDirectory() as d:
    r = walk(StubPage(), [("f", [("a", flaky)])], d)
    check("4 flaky step retried once, then fine", len(calls) == 2 and r == [])


def broken(page, base):
    raise RuntimeError("bug")


with tempfile.TemporaryDirectory() as d:
    try:
        walk(StubPage(), [("f", [("a", broken)])], d)
        check("4b a step failing twice raises", False)
    except RuntimeError:
        check("4b a step failing twice raises", True)

# 5. the real flows: names and the two required flows
names = [n for n, _ in F.FLOWS]
check("5 flows list and card exist", names[:2] == ["list", "card"])
check("5b views 390 and 375, light and dark",
      [v["width"] for v in F.VIEWS] == [390, 375] and F.MODES == ("light", "dark"))
with tempfile.TemporaryDirectory() as d:
    p = StubPage(missing=["#list li"])
    r = walk(p, F.FLOWS, d)
    check("5c the real list flow reports a missing list",
          any(x["key"] == "ux:list:missing:#list-li" for x in r))

# 5d. phase 5: ask, approve bar, gsu deck, Verify ok and problem
check("5d phase 5 flows are in FLOWS",
      {"ask", "approve-bar", "gsu-deck", "verify-ok", "verify-problem"}
      <= set(names))
with tempfile.TemporaryDirectory() as d:
    p = StubPage()
    r = walk(p, F.FLOWS, d)
    check("5e every flow walks on a page that has all elements", r == [])
    check("5f ask flow types into #text and taps #send",
          "fill:#text:" + F.ASK_REPLY in p.calls and "click:#send" in p.calls)
    check("5g gsu swipe up (approve), Verify swipe right (ok) and left (problem)",
          "swipe:[0, -120]" in p.calls and "swipe:[120, 0]" in p.calls
          and "swipe:[-120, 0]" in p.calls)
    check("5h Verify ok taps the Good button, problem taps the send button",
          "click:#deckv .deckquick >> nth=0" in p.calls
          and "click:#deckv .deckb .deckyes" in p.calls)
    check("5i deck data is mocked and mocks are cleared between flows",
          any(c.startswith("route:**/api/gsu-plan") for c in p.calls)
          and any(c.startswith("route:**/api/issue/5") for c in p.calls)
          and p.calls.count("unroute_all") >= 4)
    check("5j a PNG and JSON per new step",
          os.path.exists(os.path.join(d, "390-light-verify-problem-sent.png"))
          and os.path.exists(os.path.join(d, "390-light-ask-send.json")))
for sel, key in (("#approve button", "ux:approve-bar:missing:#approve-button"),
                 ("#send", "ux:ask:missing:#send"),
                 ("#gsubtn:not([hidden])", None),
                 ("text=Card 1 of 1", None),
                 ("text=What went wrong?", None)):
    with tempfile.TemporaryDirectory() as d:
        r = walk(StubPage(missing=[sel]), F.FLOWS, d)
        ok = bool(r) and (key is None or key in [x["key"] for x in r])
        check("5k missing %r is a finding, not a crash" % sel, ok)

# 5l. phase 6: schedule day/week/month, activity, your time, settings,
# new issue, help menu
check("5l phase 6 flows are in FLOWS",
      {"schedule", "activity", "your-time", "settings", "new-issue",
       "help-menu"} <= set(names))
with tempfile.TemporaryDirectory() as d:
    p = StubPage()
    r = walk(p, F.FLOWS, d)
    check("5m schedule opens the day, week and month views",
          all("goto:http://x/schedule?view=%s" % v in p.calls
              for v in ("24h", "week", "month")))
    check("5n activity and Your time are opened by address",
          "goto:http://x/activity" in p.calls and "goto:http://x/stats" in p.calls)
    check("5o settings via ? menu, new issue typed and closed",
          "click:#hset" in p.calls and "click:#setclose" in p.calls
          and "fill:#ntitle:walker test title" in p.calls
          and "click:#newclose" in p.calls)
    check("5p a PNG per new flow",
          all(os.path.exists(os.path.join(d, "390-light-%s.png" % n))
              for n in ("schedule-month", "activity-open", "your-time-open",
                        "settings-close", "new-issue-close", "help-menu-open")))
for sel, key in (("#hset", "ux:settings:missing:#hset"),
                 ("#ntitle", "ux:new-issue:missing:#ntitle"),
                 ("nav.sv a[aria-current]", None),
                 ("#atab tr", "ux:activity:missing:#atab-tr")):
    with tempfile.TemporaryDirectory() as d:
        r = walk(StubPage(missing=[sel]), F.FLOWS, d)
        ok = bool(r) and (key is None or key in [x["key"] for x in r])
        check("5q missing %r is a finding, not a crash" % sel, ok)

# 6. dedupe
a = {"key": "k"}
check("6 same key at two views is one finding",
      F.dedupe([a, dict(a), {"key": "j"}]) == [a, {"key": "j"}])

# 7. RAM skip: exit 3 before any browser
with tempfile.TemporaryDirectory() as d:
    mi = os.path.join(d, "meminfo")
    open(mi, "w").write("MemAvailable:  512000 kB\n")
    os.environ["FLOWS_MEMINFO"] = mi
    check("7 500 MB available -> low_ram", F.low_ram() == 500)
    check("7b main exits 3", F.main(["flows.py", "http://x", d]) == 3)
    open(mi, "w").write("MemAvailable:  2048000 kB\n")
    check("7c 2000 MB available -> not low", F.low_ram() is None)
    open(mi, "w").write("garbage\n")
    check("7d unreadable meminfo fails open", F.low_ram() is None)
check("8 no args -> usage, exit 2", F.main(["flows.py"]) == 2)

print("%d failed check(s)" % len(fails))
sys.exit(1 if fails else 0)
