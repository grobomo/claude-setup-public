#!/usr/bin/env python3
"""#1639: the overlay opened or tapped last is in front. Static check
(the browser check is in take-screenshots.py): the overlays start at
z-index 21 and front() lifts one above the others on open and tap;
? and the picture views stay above the whole band (9000+)."""
import re, sys
src = open(__file__.rsplit("/", 1)[0] + "/../serve-comms-app.py").read()
fails = 0
def check(name, ok):
    global fails
    print(("ok   " if ok else "FAIL ") + name)
    fails += 0 if ok else 1
def z(sel):
    m = re.findall(re.escape(sel) + r"\{[^}]*?z-index:(\d+)", src)
    return int(m[-1]) if m else None  # the last rule wins
band = [z("#chatpanel"), z("#setmodal"), z("#newmodal"), z("#modal")]
check("chat and issue at 21, settings and new issue at 23 (over the issue title bar 22)", band == [21, 23, 23, 21])
check("? and picture views above the band",
      all((z(s) or 0) >= 9000 for s in ("#help", "#helpmenu", "#bigpic", "#mdview")))
check("full-screen deck and note views stay above ? (their x)",
      all((z(s) or 0) > z("#help") for s in (".deckv", "#ndet")))
check("? menu above ?", z("#helpmenu") > z("#help"))
check("banner and toast above ?", z("#lbanner") > z("#helpmenu"))
check("front() sets a rising z-index",
      "function front(e){e.style.zIndex=++ZF;" in src)
check("front() runs when an overlay is shown",
      'MutationObserver(function(){if(!e.hidden)front(e)})' in src)
check("front() runs on tap inside an overlay",
      'addEventListener("pointerdown",function(){front(e)},true)' in src)
check("it covers new issue, chat and settings",
      '[nm,pan,g("setmodal"),g("modal")].forEach' in src)
check("issue title bar sits above #modal",
      (z("body.conv:has(#modal:not([hidden])) h1") or 0) > z("#modal"))
print(f"failed {fails}")
sys.exit(1 if fails else 0)
