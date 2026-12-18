#!/usr/bin/python3 -I
"""flows.py BASE_URL OUT_DIR: walk the app like a user (#1132, phase 4).

Phase 4 of wiki/plans/ux-walker.md. The runner walks every flow of
FLOWS at 390x844 and 375x667, light and dark. Each step saves
OUT_DIR/VIEW-MODE-FLOW-STEP.png and .json (the page facts of facts.py,
checks_layout.py and checks_look.py) and runs the rule checks on them.
OUT_DIR/findings.json is {"findings": [...]} in the input shape of
file-ux-cards.py (kind "rule"). OUT_DIR is the state dir of one run;
run-ux-walker-agent.py can read the same folder (PNG + JSON).

A flow is one entry of FLOWS: (name, [(step, fn), ...]). fn(page, base)
does the taps of the step; need(page, SEL) is how it asks for an
element. A missing element ends the flow at that step and is a finding
(key ux:FLOW:missing:SEL, rule "flow"). A failing step is retried once
(plan risk "flaky flows") before it counts. A new flow is one new entry.

Run it on the sample-data copy in the offline browser container:
  tools/check-comms-app-browser --run \\
    modules/claude/role-agents/ux-walker/flows.py DIR
Exit 0 walked (findings or not: read findings.json), 2 error (one line
saying why), 3 skipped: MemAvailable under CHECK_MIN_MB (800), so a
small server delays the walk instead of swapping (plan decision 6).
"""
import importlib.util
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
MIN_MB = int(os.environ.get("CHECK_MIN_MB") or 800)
VIEWS = ({"width": 390, "height": 844}, {"width": 375, "height": 667})
MODES = ("light", "dark")
STEP_MS = 8000


def _load(name):
    spec = importlib.util.spec_from_file_location(
        name, os.path.join(HERE, name + ".py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


facts_mod = _load("facts")
layout = _load("checks_layout")
look = _load("checks_look")


class Missing(Exception):
    """An element a flow needs is not on the page."""


def need(page, sel, ms=STEP_MS):
    """Wait for SEL to be visible; raise Missing if it never is."""
    try:
        page.wait_for_selector(sel, state="visible", timeout=ms)
    except Exception as e:  # noqa: BLE001 -- playwright Timeout
        raise Missing(sel) from e


# --- the flows ----------------------------------------------------------

def _open_list(page, base):
    page.goto(base + "/", timeout=15000)
    need(page, "#list li")


def _scroll(page, base):
    page.evaluate("window.scrollTo(0, document.body.scrollHeight)")
    page.wait_for_timeout(200)


def _tap_first_card(page, base):
    _open_list(page, base)
    need(page, "#list li:not(.grp)")
    page.click("#list li:not(.grp) >> nth=0")
    need(page, "#modal #title")
    need(page, "#comments")


def _back(page, base):
    need(page, "#close")
    page.click("#close")
    need(page, "#list li")


ASK_CARD = "#list li:not(.grp):has-text('needs you')"
ASK_REPLY = "walker test reply"


def _open_ask(page, base):
    _open_list(page, base)
    need(page, ASK_CARD)
    page.click(ASK_CARD)
    need(page, "#comments .c")
    need(page, "#text")


def _type_reply(page, base):
    page.fill("#text", ASK_REPLY)


def _send_reply(page, base):
    need(page, "#send")
    page.click("#send")
    need(page, "#comments .c:has-text('%s')" % ASK_REPLY)


def _approve_bar(page, base):
    _open_list(page, base)
    need(page, "#approve button")


def _clear_routes(page):
    """Drop the mocks of an earlier flow (a flow that broke may have left them)."""
    fn = getattr(page, "unroute_all", None)
    if fn:
        fn()


# The decks (gsu plan, Verify cards) read their data from api/gsu-* and
# api/issue; like take-screenshots.py the walker mocks those replies, so
# the walk never depends on server state and never posts anything.
SWIPE_JS = (
    '([dx,dy])=>{const c=document.querySelector("#deckv .deckc"),x=195,y=400;'
    'const f=(t,X,Y)=>{const e=new Event(t,{bubbles:true});'
    'Object.defineProperty(e,"touches",{value:X==null?[]:[{clientX:X,clientY:Y}]});'
    'c.dispatchEvent(e)};f("touchstart",x,y);f("touchmove",x+dx,y+dy);f("touchend",null)}')
GSU_STEPS = [{"id": "7:%d:0000000%d" % (k, k), "n": 7, "k": k,
              "title": "Fix thing", "cmd": "/usr/bin/step %d" % k,
              "line": "Does thing %d" % k} for k in (1, 2)]


def swipe(page, dx, dy):
    page.evaluate(SWIPE_JS, [dx, dy])


def _gsu_open(page, base):
    _open_list(page, base)
    _clear_routes(page)
    page.route("**/api/gsu-plan", lambda r: r.fulfill(json={
        "steps": GSU_STEPS, "answers": {}, "plan": None, "blockers": []}))
    page.route("**/api/gsu-decide", lambda r: r.fulfill(json={"ok": True, "n": 7}))
    page.route("**/api/gsu-plan-ok", lambda r: r.fulfill(
        json={"ok": True, "plan": {}, "errors": []}))
    page.click("#upd")
    need(page, "#gsubtn:not([hidden])")
    page.click("#gsubtn")
    need(page, "#deckv .decksum")


def _gsu_approve_swipe(page, base):
    swipe(page, 0, -120)  # up = approve, next card
    need(page, "text=Step 2 of 2")


def _gsu_approve_button(page, base):
    need(page, "#deckv .deckyes")
    page.click("#deckv .deckyes")
    need(page, "text=Approve all steps in the gsu plan?")


def _gsu_close(page, base):
    need(page, "#deckv .deckx")
    page.click("#deckv .deckx")
    page.wait_for_selector("#deckv", state="detached")
    _clear_routes(page)


def _verify_open(n):
    """Open the Verify deck with one card, number n."""
    def f(page, base):
        _open_list(page, base)
        _clear_routes(page)
        page.route("**/api/issue/%d?show=50" % n, lambda r: r.fulfill(json={
            "n": n, "comments": [
                {"body": "Merged.\n\n## How to test\n1. Open card %d\n2. Tap ok" % n}]}))
        page.route("**/api/reply", lambda r: r.fulfill(json={"ok": True}))
        page.evaluate(
            '(L)=>{localStorage.setItem("list",JSON.stringify(L));'
            'localStorage.removeItem("ok%d");const u=document.getElementById("upd");'
            'u.click();u.click();document.getElementById("vfbtn").click()}' % n,
            [{"n": n, "title": "Card %d" % n, "status": "Verify"}])
        need(page, "text=Card 1 of 1")
        need(page, "text=Open card %d" % n)
    return f


def _verify_ok(page, base):
    swipe(page, 120, 0)  # right = comment form, Good first
    need(page, "text=Your comment")
    need(page, "#deckv .deckquick")


def _verify_ok_send(page, base):
    page.click("#deckv .deckquick >> nth=0")
    need(page, "text=All Verify cards seen.")


def _verify_problem(page, base):
    swipe(page, -120, 0)  # left = problem, text first
    need(page, "text=What went wrong?")
    page.fill("#deckv textarea", "walker test problem")


def _verify_problem_send(page, base):
    page.click("#deckv .deckb .deckyes")
    need(page, "text=All Verify cards seen.")


FLOWS = [
    ("list", [("open", _open_list), ("scroll", _scroll)]),
    ("card", [("open", _tap_first_card), ("back", _back)]),
    ("ask", [("open", _open_ask), ("type", _type_reply), ("send", _send_reply)]),
    ("approve-bar", [("open", _approve_bar)]),
    ("gsu-deck", [("open", _gsu_open), ("swipe", _gsu_approve_swipe),
                  ("last", _gsu_approve_button), ("close", _gsu_close)]),
    ("verify-ok", [("open", _verify_open(5)), ("form", _verify_ok),
                   ("sent", _verify_ok_send), ("close", _gsu_close)]),
    ("verify-problem", [("open", _verify_open(6)), ("form", _verify_problem),
                        ("sent", _verify_problem_send), ("close", _gsu_close)]),
]


# --- phase 6: schedule, activity, your time, settings, new issue, help ---

def _help_menu(page, base):
    _open_list(page, base)
    need(page, "#help")
    page.click("#help")
    need(page, "#helpmenu")


def _help_close(page, base):
    page.click("#help")  # the ? button toggles the menu


def _settings_open(page, base):
    _help_menu(page, base)
    need(page, "#hset")
    page.click("#hset")
    need(page, "#setclose")


def _settings_close(page, base):
    page.click("#setclose")
    page.wait_for_selector("#setclose", state="hidden")


def _new_open(page, base):
    _open_list(page, base)
    need(page, "#new")
    page.click("#new")
    need(page, "#ntitle")


def _new_type(page, base):
    page.fill("#ntitle", "walker test title")


def _new_close(page, base):
    need(page, "#newclose")
    page.click("#newclose")
    page.wait_for_selector("#ntitle", state="hidden")


def _goto_need(path, sel):
    """Open a page of the app by address and wait for SEL."""
    def f(page, base):
        page.goto(base + path, timeout=15000)
        need(page, sel)
    return f


def _sched_view(view):
    return _goto_need("/schedule?view=%s" % view, "nav.sv a[aria-current]")


FLOWS += [
    ("schedule", [("day", _sched_view("24h")), ("week", _sched_view("week")),
                  ("month", _sched_view("month"))]),
    ("activity", [("open", _goto_need("/activity", "#atab tr"))]),
    ("your-time", [("open", _goto_need("/stats", "h1"))]),
    ("settings", [("open", _settings_open), ("close", _settings_close)]),
    ("new-issue", [("open", _new_open), ("type", _new_type),
                   ("close", _new_close)]),
    ("help-menu", [("open", _help_menu), ("close", _help_close)]),
]


# --- the runner ---------------------------------------------------------

def low_ram():
    """MemAvailable in MB if under MIN_MB, else None."""
    path = os.environ.get("FLOWS_MEMINFO") or "/proc/meminfo"
    try:
        for line in open(path):
            if line.startswith("MemAvailable:"):
                mb = int(line.split()[1]) // 1024
                return mb if mb < MIN_MB else None
    except (OSError, ValueError, IndexError):
        pass
    return None  # unreadable: fail open, like the other RAM checks


def missing_finding(flow, step, sel, view_w, mode):
    sel_s = layout._slug(sel)
    return {"key": "ux:%s:missing:%s" % (flow, sel_s),
            "title": ("flow %s: %s not found at step %s" % (flow, sel, step))[:100],
            "body": "Flow %s, step %s, %d px wide, %s mode: the element %s "
                    "was not on the page, so the flow could not go on. "
                    "Principle: a user can finish the path."
                    % (flow, step, view_w, mode, sel),
            "kind": "rule"}


def snap(page, out, name, console, page_id):
    """Facts + PNG of the page now; return the findings of the checks.
    page_id (flow-step, no view or mode) is the PAGE of the finding key,
    so the same problem at 390 and 375 px, light and dark, is one card."""
    f = facts_mod.collect(page, console)
    layout.add_layout_facts(page, f)
    look.add_look_facts(page, f)
    with open(os.path.join(out, name + ".json"), "w") as fh:  # plain-write: one-shot output of this run
        json.dump(f, fh, indent=1)
    page.screenshot(path=os.path.join(out, name + ".png"))
    return layout.findings(page_id, f) + look.findings(page_id, f)


def _try(fn, page, base):
    """Run a step; one retry on failure. Returns None or the exception."""
    err = None
    for _ in range(2):
        try:
            fn(page, base)
            return None
        except Exception as e:  # noqa: BLE001
            err = e
    return err


def walk(page, base, out, flows, view_w, mode, console):
    """One flow list in one open page; returns findings."""
    found = []
    for flow, steps in flows:
        for step, fn in steps:
            del console[:]
            err = _try(fn, page, base)
            name = "%d-%s-%s-%s" % (view_w, mode, flow, step)
            if isinstance(err, Missing):
                found.append(missing_finding(flow, step, str(err), view_w, mode))
                snap(page, out, name + "-missing", console, flow + "-" + step)
                break  # the flow cannot go on
            if err is not None:
                raise err
            found += snap(page, out, name, console, flow + "-" + step)
    return found


def dedupe(found):
    """A finding seen at several views or modes is one card: keep the first."""
    seen, res = set(), []
    for f in found:
        if f["key"] not in seen:
            seen.add(f["key"])
            res.append(f)
    return res


def main(argv):
    if len(argv) < 3:
        print(__doc__.splitlines()[0]); return 2
    mb = low_ram()
    if mb is not None:
        print("skipped: MemAvailable %d MB under %d MB" % (mb, MIN_MB)); return 3
    base, out = argv[1].rstrip("/"), argv[2]
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("no playwright (see tools/check-comms-app-browser --run)"); return 2
    found = []
    try:
        with sync_playwright() as p:
            cdp = os.environ.get("PW_CDP_URL")
            b = (p.chromium.connect_over_cdp(cdp) if cdp
                 else p.chromium.launch(channel="chrome"))
            for view in VIEWS:
                for mode in MODES:
                    ctx = b.new_context(viewport=view, locale="en-US",
                                        color_scheme=mode)
                    page = ctx.new_page()
                    page.set_default_timeout(15000)
                    console = facts_mod.watch_console(page)
                    found += walk(page, base, out, FLOWS, view["width"],
                                  mode, console)
                    ctx.close()
            b.close()
    except Exception as e:  # noqa: BLE001 -- one line for the journal
        print("flows failed: %s" % re.sub(r"\s+", " ", str(e))[:160]); return 2
    found = dedupe(found)
    with open(os.path.join(out, "findings.json"), "w") as fh:  # plain-write: one-shot output of this run
        json.dump({"findings": found}, fh, indent=1)
    print("flows: %d findings" % len(found))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
