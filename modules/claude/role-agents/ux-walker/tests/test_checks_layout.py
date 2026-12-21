#!/usr/bin/env python3
"""Tests for ux-walker/checks_layout.py (#1055). Run: python3 -I THIS_FILE.

Facts are plain dicts (the shape facts.py writes), so no browser is needed.
A mutation of the fixture (a shrunk button) must make its check fail.
"""
import copy
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import checks_layout as C  # noqa: E402

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


def box(sel, text, x, y, w, h):
    return {"sel": sel, "text": text, "x": x, "y": y, "w": w, "h": h}


GOOD = {
    "view_w": 390, "doc_w": 390, "overflow": [], "first_card_top": 250,
    "clipped": [],
    "boxes": [box("#back", "Back", 10, 10, 60, 48),
              box("#prio", "P3", 20, 66, 80, 48),
              box("#send", "Send", 10, 300, 100, 44)],
}


def rules(f):
    return sorted({v["rule"] for v in C.check(f)})


check("1 good page: no violation", C.check(GOOD) == [])

m = copy.deepcopy(GOOD)
m["boxes"][2]["h"] = 30  # shrink the Send button
check("2 mutation: 30 px button -> tap44", rules(m) == ["tap44"])
check("2b the violation names the element", C.check(m)[0]["element"] == "#send")
m = copy.deepcopy(GOOD)
m["boxes"][2]["w"] = 43
check("2c 43 px wide is flagged, 44 is not", rules(m) == ["tap44"])

m = copy.deepcopy(GOOD)
m["boxes"][1]["y"] = 58  # select touches Back (gap 0)
check("3 Back touching another control -> gap48", "gap48" in rules(m))
m["boxes"][1]["y"] = 62  # gap 4
check("3b gap 4 px flagged", "gap48" in rules(m))
m["boxes"][1]["y"] = 66  # gap 8 again
check("3c gap 8 px passes", rules(m) == [])
m = copy.deepcopy(GOOD)
m["boxes"][0]["h"] = 44  # Back 44 px high: under 48
check("3d Back under 48 px -> gap48", "gap48" in rules(m))
m = copy.deepcopy(GOOD)
m["boxes"].append(box("#x", "x", 10, 400, 44, 44))
check("3e a small x control must be 48", "gap48" in rules(m))
m = copy.deepcopy(GOOD)
m["boxes"].append(box("#inner", "ok", 12, 12, 50, 44))
check("3f a control nested in Back is not a neighbour",
      "gap48" not in rules(m))
m = copy.deepcopy(GOOD)
m["boxes"][2]["text"] = "Delete"
m["boxes"].append(box("#next", "Edit", 10, 348, 100, 44))  # 4 px below
check("3g Delete 4 px from Edit -> gap48", "gap48" in rules(m))

m = copy.deepcopy(GOOD)
m["first_card_top"] = 301
check("4 first card at 301 -> firstcard", rules(m) == ["firstcard"])
m["first_card_top"] = 300
check("4b 300 passes", rules(m) == [])
m["first_card_top"] = None
check("4c not the list page: skipped", rules(m) == [])
del m["first_card_top"]
check("4d fact missing: skipped", rules(m) == [])

m = copy.deepcopy(GOOD)
m["overflow"] = [box("#wide", "", -5, 100, 500, 40)]
check("5 element past the edge -> overflow", rules(m) == ["overflow"])
m = copy.deepcopy(GOOD)
m["doc_w"] = 500
check("5b document wider than view -> overflow", rules(m) == ["overflow"])

m = copy.deepcopy(GOOD)
m["clipped"] = [{"sel": ".chip", "text": "Waiting for appro", "why": "cut"},
                {"sel": ".c2", "text": "approval", "why": "split"}]
check("6 clipped and split words -> clipped x2",
      [v["rule"] for v in C.check(m)] == ["clipped", "clipped"])

m = copy.deepcopy(GOOD)
m["boxes"][2]["h"] = 30
m["boxes"].append(dict(m["boxes"][2]))  # same element twice
check("7 same rule + element is reported once", len(C.check(m)) == 1)
f = C.findings("issue 1", m)
check("7b finding key is ux:PAGE:RULE:ELEMENT, no spaces",
      f[0]["key"] == "ux:issue-1:tap44:#send" and f[0]["kind"] == "rule")
check("7c title at most 100 chars", all(len(x["title"]) <= 100 for x in f))

# 8. SVG text has no innerText (#1516): LAYOUT_JS must not call it bare.
check("8 LAYOUT_JS never reads innerText without a fallback",
      "e.innerText.trim" not in C.LAYOUT_JS and "innerText ??" in C.LAYOUT_JS)
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    sync_playwright = None
    print("skip 8b browser part: no playwright here")
if sync_playwright:
    with sync_playwright() as p:
        cdp = os.environ.get("PW_CDP_URL")
        b = (p.chromium.connect_over_cdp(cdp) if cdp
             else p.chromium.launch(channel="chrome"))
        page = b.new_context().new_page()
        page.set_content('<p>hi</p><svg width="100" height="30">'
                         '<text x="0" y="20">chart label</text></svg>')
        try:
            r = page.evaluate(C.LAYOUT_JS)
            err = None
        except Exception as ex:  # noqa: BLE001
            r, err = None, str(ex)
        b.close()
    check("8b SVG <text> page runs LAYOUT_JS without error: %s" % err,
          r is not None and "clipped" in r)

print("%d failed check(s)" % len(fails))
sys.exit(1 if fails else 0)
