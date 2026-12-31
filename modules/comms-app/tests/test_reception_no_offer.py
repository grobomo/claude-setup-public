#!/usr/bin/env python3
"""test_reception_no_offer.py: a reply ending in an offer is flagged (#4550).
Run: python3 -I test_reception_no_offer.py
"""
import os, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import route_tags as rt
src = open(os.path.join(H, "..", "serve-comms-app.py")).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


bad = ["Done reading.\nIf you want, I can send a short message.",
       "Noted. Tell me what you want next.",
       "Want me to send it?", "I can send a short message to it."]
good = ["I sent it.\nROUTE: new fix",
        "I sent your request; it is queued.",
        "If you want details, they are in wiki/x.md."]
for t in bad:
    check("flagged: " + t[-30:], rt.offer_unsent(t, 0))
for t in good:
    check("kept: " + t[-30:], not rt.offer_unsent(t, 0))
check("kept when a ROUTE was sent", not rt.offer_unsent(bad[0], 1))
check("server re-asks with OFFER_ASK", "route_tags.OFFER_ASK" in src
      and "offer_unsent(answer" in src)
check("prompt bans the offer", "Never end with an offer" in src)
print("failed %d" % fails)
sys.exit(1 if fails else 0)
