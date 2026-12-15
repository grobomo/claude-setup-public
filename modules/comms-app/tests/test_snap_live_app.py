#!/usr/bin/env python3
"""Tests for tools/snap-live-app (#647). Run: python3 -I THIS_FILE.

Plain-Python parts (due rule, retention, dedup of cards, inventory
equals checks) run anywhere. The browser part (a fake page with one
unboxed worker block must fail) needs python playwright and Chrome and
is skipped without them (CI runs it from take-screenshots.sh).
"""
import importlib.machinery
import importlib.util
import os
import re
import stat
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
loader = importlib.machinery.SourceFileLoader("snap", os.path.join(ROOT, "tools", "snap-live-app"))
spec = importlib.util.spec_from_loader("snap", loader)
snap = importlib.util.module_from_spec(spec)
loader.exec_module(snap)

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name, flush=True)
    if not ok:
        fails.append(name)


def fake_board(d, open_rc="0"):
    """A board stand-in: add prints 'Queued: #N title' and logs the call;
    is-open exits with the number in file `rc` (0 open, 1 closed)."""
    p = os.path.join(d, "board")
    with open(p, "w") as f:
        f.write("""#!/bin/sh
case "$1" in
 add) n=$(( $(cat "%(d)s/next" 2>/dev/null || echo 100) + 1 )); echo $n > "%(d)s/next"
      echo "$*" | tr '\n' ' ' >> "%(d)s/log"; echo >> "%(d)s/log"; echo "Queued: #$n $3" ;;
 is-open) exit "$(cat "%(d)s/rc")" ;;
esac
""" % {"d": d})
    os.chmod(p, stat.S_IRWXU)
    with open(os.path.join(d, "rc"), "w") as f:
        f.write(open_rc)
    return p


def calls(d):
    try:
        return open(os.path.join(d, "log")).read().splitlines()
    except OSError:
        return []


# 1. the wiki list equals the tool's checks
inv = open(os.path.join(ROOT, "wiki", "ux-check-inventory.md")).read()
names = set(re.findall(r"^\| `([a-z0-9-]+)` \|", inv, re.M))
check("T1 inventory page lists exactly the tool's checks", names == set(snap.CHECKS))
check("T1b inventory has 'every Claude block' card rule", "every Claude block" in inv)
check("T1c inventory has the Now why-row rule (#658)", "every Now card has" in inv and "`now-has-why`" in inv)

# 2. due rule
now = 1_000_000
check("T2a never run: due", snap.is_due(now, None, False))
check("T2b 1 h ago, nothing in Verify: not due", not snap.is_due(now, now - 3600, False))
check("T2c 6 h ago: due", snap.is_due(now, now - 6 * 3600, False))
check("T2d 40 min ago, ux card in Verify: due", snap.is_due(now, now - 2400, True))
check("T2e 10 min ago, ux card in Verify: not due", not snap.is_due(now, now - 600, True))
cards = [{"status": "Verify", "labels": ["ux"]}, {"status": "Queued", "labels": ["ux"]},
         {"status": "Verify", "labels": ["other"]}]
# labels must exist on the board repo (review of #442: P2, comms-app did not).
# Fixed list of labels known to exist there; widen it only after `gh label list`.
BOARD_LABELS = {"ux", "bug", "by-claude", "pinned", "blocked", "worker-ok"}
check("T2h every label the tool uses exists on the board",
      snap.LABEL in BOARD_LABELS and set(snap.CARD_LABELS) <= BOARD_LABELS)
check("T2f Verify + label ux found", snap.has_verify_card(cards))
check("T2g Queued with label, or Verify without it: no", not snap.has_verify_card(cards[1:]))

# 3. retention: newest 20 stay
with tempfile.TemporaryDirectory() as d:
    for i in range(25):
        open(os.path.join(d, "snap-20261201-%06d.png" % i), "w").close()
    open(os.path.join(d, "cards.json"), "w").write("{}")
    gone = snap.prune(d)
    left = sorted(f for f in os.listdir(d) if f.startswith("snap-"))
    check("T3a 25 PNGs -> 20 kept", len(left) == 20 and len(gone) == 5)
    check("T3b the oldest went, the newest stayed",
          left[0].endswith("000005.png") and left[-1].endswith("000024.png"))
    check("T3c other files stay", os.path.exists(os.path.join(d, "cards.json")))

# 4. cards: one per check, dedup while open, new one when closed
with tempfile.TemporaryDirectory() as d:
    b = fake_board(d)
    bad = {"block-has-card": ["claude: block has no card under it"], "fits-390": ["x"]}
    made = snap.file_cards(bad, "/s/snap.png", d, b)
    check("T4a two failed checks -> two cards", made == ["block-has-card", "fits-390"] and len(calls(d)) == 2)
    check("T4b card has the ux label in Queued, names check and PNG",
          "--label ux" in calls(d)[0] and "UX check failed: block-has-card" in calls(d)[0]
          and "/s/snap.png" in calls(d)[0])
    made = snap.file_cards(bad, "/s/snap2.png", d, b)
    check("T4c same failure while card open: no second card", made == [] and len(calls(d)) == 2)
    open(os.path.join(d, "rc"), "w").write("3")
    check("T4d board down (is-open 3): no card", snap.file_cards(bad, "/p", d, b) == [])
    open(os.path.join(d, "rc"), "w").write("1")
    made = snap.file_cards({"fits-390": ["x"]}, "/s/snap3.png", d, b)
    check("T4e card closed, still failing: a new card", made == ["fits-390"] and len(calls(d)) == 3)

# 5. browser: fake page with one unboxed worker block
CSS = """<style>
[data-w=claude]{background:#eee;border:1px solid #66a}[data-w=claude2]{background:#fee;border:1px solid #a66}
li,.cb{margin:0;padding:4px;font-size:14px;list-style:none}ul{padding:0;margin:0}
</style>"""
def page(extra_block):
    return (CSS + '<h1>t</h1><div id="cstat"></div><ul id="nowl">'
            '<div class="cb" data-w="claude" data-on="1">Manager: x</div><li data-w="claude">#1 card</li>'
            '<div class="cb" data-w="claude2" data-on="1">claude2: y</div><li data-w="claude2">#2 card</li>'
            + extra_block + '</ul>')
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    print("skip browser tests: playwright not installed")
    sync_playwright = None
if sync_playwright:
    with sync_playwright() as pw:
        b = pw.chromium.launch(channel="chrome")
        pg = b.new_page(viewport={"width": 390, "height": 844})
        pg.set_content(page(""))
        check("T5a good page: no check fails", snap.run_checks(pg) == {})
        pg.set_content(page('<div class="cb" data-w="claude5" data-on="1">claude5: z</div>'))
        bad = snap.run_checks(pg)
        check("T5b worker block with no card: block-has-card fails", "block-has-card" in bad)
        check("T5c worker with no color: same-style fails", "same-style" in bad)
        pg.set_content(page('<div class="cb" data-w="claude2" data-on="1" style="width:900px">w</div>'))
        check("T5d too wide: fits-390 fails", "fits-390" in snap.run_checks(pg))
        # #658: a Now card needs its worker's block or a why row above it
        WHY = '<div class="wy" data-w="claude2">claude2: PR 414 waiting for review</div>'
        pg.set_content(page(WHY + '<li data-w="claude2" data-n="7">#7 card</li>'))
        check("T5e why row in the worker's color: no check fails", snap.run_checks(pg) == {})
        pg.set_content(page('<li data-n="8">#8 nobody holds it</li>'))
        bad = snap.run_checks(pg)
        check("T5f Now card with no block, no why row: now-has-why fails",
              bad.get("now-has-why") == ["#8: no worker block and no why row above it"])
        pg.set_content(page(WHY.replace("claude2", "claude3", 1) + '<li data-w="claude2" data-n="9">#9</li>'))
        check("T5g why row of another worker: now-has-why fails", "now-has-why" in snap.run_checks(pg))
        pg.set_content(page('<div class="wy" data-w="claude2"> </div><li data-w="claude2" data-n="10">#10</li>'))
        check("T5h empty why row: now-has-why fails", "now-has-why" in snap.run_checks(pg))
        b.close()

print("%d failed" % len(fails))
sys.exit(1 if fails else 0)
