#!/usr/bin/env python3
"""test_now_route.py: the #643 fixture answers api/list at once (#867).

now_count() in take-screenshots.py needs class "drop" to stay on the
Now status blocks. If the tap's api/list?fresh=1 reply waits on the
server (route.fetch()), a loaded host answers after 400 ms, the 2nd
drop() clears "drop" and skips every row, and the check fails with
"fixture missed the drop path". This pins: the handler never calls
route.fetch(), answers plain and ?fresh=1 alike, and now_count()
uses it. No browser needed; the real run is now_count() (CI).
Run: python3 -I test_now_route.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, "lib"))
from now_route import now_list_handler  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


class Req:
    def __init__(self, url):
        self.url = url


class FakeRoute:
    def __init__(self, url):
        self.request = Req(url)
        self.sent = None
        self.fetched = False

    def fetch(self):  # a network wait: the #867 cause
        self.fetched = True
        raise AssertionError("route.fetch() called")

    def fulfill(self, json=None, **kw):
        self.sent = json

    def fallback(self):
        self.sent = "fallback"


WS = ["claude", "claude2", "claude3", "claude4", "claude5"]
row = {"n": 1, "title": "base", "status": "Queued", "grp": "g",
       "pin": True, "w": "", "labels": ["x"]}
h = now_list_handler(row, WS)
got = {}
for u in ("http://h/api/list", "http://h/api/list?fresh=1",
          "http://h/api/list?fresh=1&done=1"):
    r = FakeRoute(u)
    try:
        h(r)
    except AssertionError:
        pass
    got[u] = r
    check("no route.fetch() for " + u, not r.fetched)
    check("fulfilled at once for " + u, isinstance(r.sent, list))

a = got["http://h/api/list"].sent
b = got["http://h/api/list?fresh=1"].sent
check("5 Now cards, one per worker",
      a is not None and [d["w"] for d in a] == WS
      and all(d["status"] == "Now" and not d["pin"] and d["grp"] == ""
              for d in a))
check("card numbers 900..904", a is not None
      and [d["n"] for d in a] == list(range(900, 905)))
check("fresh reply equals the first (same data: no redraw)", a == b)
if a:
    a[0]["labels"].append("y"); a[0]["w"] = "zz"
c = FakeRoute("http://h/api/list?fresh=1"); h(c)
check("each reply is a fresh copy", c.sent and c.sent[0]["w"] == "claude"
      and c.sent[0]["labels"] == ["x"] and row["labels"] == ["x"])

src = open(os.path.join(H, "take-screenshots.py")).read()
i = src.index("def now_count(")
body = src[i:src.index("\ndef ", i + 1)]
check("now_count() routes api/list with now_list_handler",
      re.search(r'page\.route\("\*\*/api/list\*", now_list_handler\(',
                body) is not None)
check("now_count() has no route fetch (no .fetch() call)",
      ".fetch()" not in body)

print("failed %d" % fails)
sys.exit(1 if fails else 0)
