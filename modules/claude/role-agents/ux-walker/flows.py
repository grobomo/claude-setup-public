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


FLOWS = [
    ("list", [("open", _open_list), ("scroll", _scroll)]),
    ("card", [("open", _tap_first_card), ("back", _back)]),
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
