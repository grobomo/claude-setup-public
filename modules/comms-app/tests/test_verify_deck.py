#!/usr/bin/env python3
"""test_verify_deck.py: Review verify cards by swipe (#574).

Server side (run for real): the deck order and filter, the empty deck,
the How-to-test extractor. Client side (no node here, so the page code
is checked as text; the real swipes run in take-screenshots.py): the
reply text each action posts, the one swipe rule, the bell-menu entry,
the empty message, the same reply path as the ok button.
Run: python3 -I test_verify_deck.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import importlib.util, os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
sp = importlib.util.spec_from_file_location("app", SRC)
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def row(n, status, title=""):
    return {"n": n, "title": title or f"t{n}", "status": status}


rows = [row(30, "Verify"), row(7, "Queued"), row(12, "Verify"), row(9, "Done"),
        row(21, "Verify"), row(3, "Now")]
check("deck: only Verify cards, lowest number first",
      [c["n"] for c in app.verify_deck(rows)] == [12, 21, 30])
check("deck: card carries its title", app.verify_deck(rows)[0]["title"] == "t12")
check("empty deck: no Verify card -> []", app.verify_deck([row(1, "Queued")]) == [])
check("empty deck: no cards at all -> []", app.verify_deck([]) == [])
check("deck order ignores input order",
      app.verify_deck(list(reversed(rows))) == app.verify_deck(rows))

hw = app.howto_of
body = "Done.\n\n## How to test\n\n1. Open the app.\n2. Tap it.\n\nTap ok if it works, problem if not.\n\n## Other\nx"
check("howto: section only, heading and next section dropped",
      hw([body]) == "1. Open the app.\n2. Tap it.\n\nTap ok if it works, problem if not.")
check("howto: newest body that has one wins", hw(["no section", body, "## How to test\nold"]).startswith("1. Open"))
check("howto: none -> empty", hw(["a", "b"]) == "" and hw([]) == "")
check("howto: heading case and level free", hw(["### HOW TO TEST\nstep"]) == "step")
check("howto: deeper heading stays inside",
      hw(["## How to test\n1. a\n### Note\nb\n## Next\nc"]) == "1. a\n### Note\nb")
check("howto: capped at 3000", len(hw(["## How to test\n" + "x" * 5000])) == 3000)

src = open(SRC).read()
deck = src[src.index('VDECK_JS = r"""'):src.index('TOP_JS = r"""')]
app_js = src[src.index('\nJS = r"""(function(){'):src.index('TOP_JS = r"""')]
check("page loads verify-deck.js (own file, deck.js is #563's)", 'src="app.js"></script><script src="verify-deck.js"' in src)
check("verify-deck.js is served", 'p == "/verify-deck.js"' in src and "VDECK_JS" in src)
check("bell menu entry shows the Verify count",
      'id="vrev"' in src and 'VREV+(k?" ("+k+")":"")' in app_js
      and 'i.status=="Verify")n++' in app_js)
check("entry sits inside the Updates (bell) view",
      re.search(r'<div id="updv" hidden>(<button id="gsubtn"[^>]*>[^<]*</button>)?<button id="vrev"', src) is not None)
check("swipe up = skip (Skip label, rotate the deck)",
      'up:{label:"Skip"}' in app_js and "cards.push(cards.shift())" in deck)
check("swipe left = 'Problem: ' + text, box required",
      'make:function(t){return"Problem: "+t}' in app_js and "write something first" in deck)
check("swipe right: ok button is first and posts OKT",
      re.search(r'buttons:\[\{label:"Good, this can be closed",text:OKT,cls:"dkok"\},\{label:HELPT,text:HELPT\}\]', app_js) is not None
      and 'var OKT="Good, this can be closed"' in app_js)
check("swipe right: help text and free comment",
      'HELPT="I need help testing"' in app_js and 'right:{label:"Comment"' in app_js
      and "make:function(t){return t}" in app_js)
check("replies use api/reply, same body as the ok button",
      'function vpost(c,text){return fetch("api/reply"' in app_js
      and "JSON.stringify({n:c.n,text:text,token:T})" in app_js)
check("empty deck message", 'empty:"No Verify cards. All caught up."' in app_js and "dkempty" in deck)
check("swipe rule: up 80 px, sideways 30% width",
      "dy<-80" in deck and "ax>w*.3" in deck and "SwipeDeck={open:open,dir:dir}" in deck)
check("failed post keeps the panel and the text", "text kept, send again" in deck and "cards.shift();draw()" in deck)
css = src[src.index("CSS += (\"#vrev"):src.index('\nJS = r"""(function(){')]
check("deck css: tokens only, 44 px targets, reduced motion",
      not re.search(r"#[0-9a-fA-F]{3,8}\b|font-size:[\d.]+(px|em)", css)
      and css.count("min-height:44px") >= 2 and "prefers-reduced-motion" in css)
check("card owns vertical drags: touch-action none, touchcancel resets (Chrome sends cancel, not end, for pan-y)",
      ".dkcard{background:var(--card);border:1px solid var(--line);border-radius:var(--r-m);padding:.7em;touch-action:none" in css
      and 'c.addEventListener("touchcancel"' in deck)
print("failed", fails)
sys.exit(1 if fails else 0)
