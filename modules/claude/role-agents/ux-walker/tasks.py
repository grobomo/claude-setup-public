#!/usr/bin/python3 -I
"""tasks.py BASE_URL OUT_DIR [SEED]: user-task UX test (#3331).

Extends flows.py (#1132). A flow looks at pages; a task does what a real
user came to do ("read a card", "start a new card") and judges it:
- plan: the steps, written before the run; expected: what should happen;
  actual: what did happen (all three go in notes.jsonl, one line per task);
- delay: a step slower than SLOW_MS is a finding;
- clicks: more clicks than the task's max_clicks is a finding ("unneeded
  clicks"); a task that cannot finish is a finding;
- random walk: SEED picks random taps on visible buttons and links (posts
  are blocked), to find what a real user finds by poking around. The same
  SEED gives the same taps, so a finding can be repeated.
OUT_DIR/notes.jsonl is the audit trail of the run; OUT_DIR/findings.json
is {"findings": [...]} for file-ux-cards.py. Run like flows.py:
  tools/check-comms-app-browser --run \\
    modules/claude/role-agents/ux-walker/tasks.py DIR
Exit 0 walked, 2 error, 3 skipped (low RAM, as flows.py).
"""
import importlib.util
import json
import os
import random
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("flows", os.path.join(HERE, "flows.py"))
flows = importlib.util.module_from_spec(spec)
spec.loader.exec_module(flows)

SLOW_MS = int(os.environ.get("TASKS_SLOW_MS") or 1500)
WALK_TAPS = 25
VIEW = {"width": 390, "height": 844}
TAP_SEL = "button:visible, a:visible, #list li:visible"


class Counter:
    """Wraps a page: counts click() calls, passes everything else on."""

    def __init__(self, page):
        self._p, self.clicks = page, 0

    def click(self, *a, **k):
        self.clicks += 1
        return self._p.click(*a, **k)

    def __getattr__(self, name):
        return getattr(self._p, name)


# Each task: name, goal, plan (text), expected (text), max_clicks, steps.
def _read_card(page, base):
    flows._tap_first_card(page, base)


def _new_card(page, base):
    flows._new_open(page, base)
    flows._new_type(page, base)
    flows._new_close(page, base)


def _change_setting(page, base):
    flows._settings_open(page, base)
    flows._settings_close(page, base)


def _find_schedule(page, base):
    flows._goto_need("/schedule?view=week", "nav.sv a[aria-current]")(page, base)


TASKS = [
    {"name": "read-card", "goal": "read what a card says",
     "plan": "open the list; tap the first card",
     "expected": "the card opens with its title and comments in 1 tap",
     "max_clicks": 1, "steps": [("open card", _read_card)]},
    {"name": "start-card", "goal": "start a new card, then change my mind",
     "plan": "open the list; tap new; type a title; close",
     "expected": "the form opens, takes text, closes in 2 taps",
     "max_clicks": 2, "steps": [("new card", _new_card)]},
    {"name": "open-settings", "goal": "look at the settings and leave",
     "plan": "open the list; tap ?; tap settings; close",
     "expected": "settings open and close in 3 taps",
     "max_clicks": 3, "steps": [("settings", _change_setting)]},
    {"name": "see-schedule", "goal": "see this week's schedule",
     "plan": "open the schedule week view",
     "expected": "the week view shows with a marked current tab, 0 taps",
     "max_clicks": 0, "steps": [("schedule", _find_schedule)]},
]


def finding(task, rule, title, body):
    return {"key": "ux:task-%s:%s" % (task, rule), "title": title[:100],
            "body": body, "kind": "flow" if rule == "failed" else "judgment"}


def run_task(page, base, task, now=time.monotonic):
    """Run one task; returns (note, findings). note has plan/expected/actual."""
    cp = Counter(page)
    note = {"task": task["name"], "goal": task["goal"], "plan": task["plan"],
            "expected": task["expected"], "steps": [], "clicks": 0}
    found, ok = [], True
    for step, fn in task["steps"]:
        t0 = now()
        err = flows._try(fn, cp, base)
        ms = int((now() - t0) * 1000)
        note["steps"].append({"step": step, "ms": ms,
                              "error": None if err is None else repr(err)[:120]})
        if err is not None:
            ok = False
            found.append(finding(task["name"], "failed",
                "task %s: cannot %s" % (task["name"], task["goal"]),
                "Task %s (%s): step '%s' failed: %s. Expected: %s. A user "
                "cannot finish this path." % (task["name"], task["goal"],
                                              step, repr(err)[:120], task["expected"])))
            break
        if ms > SLOW_MS:
            found.append(finding(task["name"], "slow",
                "task %s: step '%s' took %d ms" % (task["name"], step, ms),
                "Task %s, step '%s' took %d ms (limit %d). Principle: "
                "feedback within a second or so." % (task["name"], step, ms, SLOW_MS)))
    note["clicks"] = cp.clicks
    if ok and cp.clicks > task["max_clicks"]:
        found.append(finding(task["name"], "clicks",
            "task %s: %d taps, expected at most %d"
            % (task["name"], cp.clicks, task["max_clicks"]),
            "Task %s (%s) took %d taps; expected at most %d. Unneeded taps."
            % (task["name"], task["goal"], cp.clicks, task["max_clicks"])))
    note["actual"] = ("done in %d taps" % cp.clicks if ok
                      else "failed at '%s'" % note["steps"][-1]["step"])
    note["ok"] = ok
    return note, found


def pick_taps(count, n, seed):
    """Seeded random order of n tap indexes (repeatable); count taps."""
    rng = random.Random(seed)
    return [rng.randrange(n) for _ in range(count)] if n else []


def random_walk(page, base, seed, console, taps=WALK_TAPS):
    """Poke at the app: seeded random taps, posts blocked. Returns (note, findings)."""
    page.route("**/*", lambda r: r.abort() if r.request.method != "GET" else r.continue_())
    page.goto(base + "/", timeout=15000)
    rng, done, found = random.Random(seed), [], []
    for i in range(taps):
        els = page.query_selector_all(TAP_SEL)
        if not els:
            break
        k = rng.randrange(len(els))
        try:
            label = (els[k].inner_text() or "")[:30].strip()
            els[k].click(timeout=3000)
        except Exception as e:  # noqa: BLE001 -- covered or moved: not a finding
            done.append({"i": i, "k": k, "skip": repr(e)[:60]})
            continue
        done.append({"i": i, "k": k, "label": label})
        page.wait_for_timeout(150)
        errs = [c for c in console if "error" in str(c).lower()]
        if errs:
            found.append(finding("random", "console-%s" % seed,
                "random taps (seed %s): console error after tap %d" % (seed, i),
                "Seed %s, tap %d on '%s': %s. Repeat: tasks.py BASE OUT %s."
                % (seed, i, label, str(errs[0])[:100], seed)))
            break
    note = {"task": "random-walk", "goal": "poke around like a user",
            "plan": "%d seeded random taps, seed %s" % (taps, seed),
            "expected": "no console error, page stays usable",
            "actual": "%d taps, %d findings" % (len(done), len(found)),
            "steps": done, "ok": not found}
    return note, found


def write_note(out, note):
    with open(os.path.join(out, "notes.jsonl"), "a") as fh:  # plain-write: audit trail, append only
        fh.write(json.dumps(note) + "\n")


def main(argv):
    if len(argv) < 3:
        print(__doc__.splitlines()[0]); return 2
    mb = flows.low_ram()
    if mb is not None:
        print("skipped: MemAvailable %d MB under %d MB" % (mb, flows.MIN_MB)); return 3
    base, out = argv[1].rstrip("/"), argv[2]
    seed = argv[3] if len(argv) > 3 else str(int(time.time()) % 100000)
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
            ctx = b.new_context(viewport=VIEW, locale="en-US")
            page = ctx.new_page()
            page.set_default_timeout(15000)
            for t in TASKS:
                note, f = run_task(page, base, t)
                write_note(out, note); found += f
            ctx.close()
            ctx = b.new_context(viewport=VIEW, locale="en-US")
            page = ctx.new_page()
            console = flows.facts_mod.watch_console(page)
            note, f = random_walk(page, base, seed, console)
            write_note(out, note); found += f
            ctx.close(); b.close()
    except Exception as e:  # noqa: BLE001 -- one line for the journal
        print("tasks failed: %s" % re.sub(r"\s+", " ", str(e))[:160]); return 2
    with open(os.path.join(out, "findings.json"), "w") as fh:  # plain-write: one-shot output of this run
        json.dump({"findings": flows.dedupe(found)}, fh, indent=1)
    print("tasks: %d findings, seed %s" % (len(found), seed))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
