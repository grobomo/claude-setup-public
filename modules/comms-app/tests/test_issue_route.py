#!/usr/bin/env python3
"""test_issue_route.py: lib/issue_route.py with fake page/route (#378).

Playwright runs only in CI (decision 0034), so this checks the helper
here without a browser. Run: python3 -I test_issue_route.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, "lib"))
from issue_route import route_issue, watch_issue_requests  # noqa: E402

BASE = "http://127.0.0.1:8999"
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


class Resp:
    def __init__(self, data, status=200):
        self.data, self.status, self.ok = data, status, status < 400

    def json(self):
        import json
        return json.loads(json.dumps(self.data))  # fresh object per call


class Request:  # page.request
    def __init__(self, page):
        self.page = page

    def get(self, url):
        self.page.gets.append(url)
        return Resp(self.page.data, self.page.status)


class Page:
    def __init__(self, status=200):
        self.status = status
        self.data = {"comments": [{"body": "c0"}], "total": 1}
        self.gets, self.routes, self.listeners = [], [], []
        self.request = Request(self)

    def evaluate(self, js):  # the real app has no SHOW global (#378)
        raise AssertionError("helper called page.evaluate(%r)" % js)

    def on(self, event, f):
        if event == "request":
            self.listeners.append(f)

    def app_get(self, path):  # the app sends a request
        for f in self.listeners:
            f(type("Q", (), {"url": BASE + path})())

    def route(self, glob, handler):
        self.routes.append((glob, handler))


class Route:
    def __init__(self, url):
        self.request = type("R", (), {"url": url})()
        self.fulfilled, self.fell_back, self.fetched = None, False, False

    def fetch(self):  # the thing #378 removes: must never be called
        self.fetched = True
        raise AssertionError("handler called route.fetch()")

    def fulfill(self, json=None):
        self.fulfilled = json

    def fallback(self):
        self.fell_back = True


def add(d):
    d["comments"].append({"body": "new"}); d["total"] += 1


# R1: one GET before the route, at the URL the app uses
p = Page()
h = route_issue(p, BASE, 2, add)
check("R1 one GET of /api/issue/2 before routing",
      p.gets == [BASE + "/api/issue/2"] and len(p.routes) == 1)
check("R1 glob matches the unroute in take-screenshots.py",
      p.routes[0] == ("**/api/issue/2*", h))
p15 = Page()
watch_issue_requests(p15)
p15.app_get("/api/issue/2?show=15")
p15.app_get("/api/issue/21")  # another issue does not change #2's query
route_issue(p15, BASE, 2, add)
check("R1 query of the app's last /api/issue/2 is kept",
      p15.gets == [BASE + "/api/issue/2?show=15"])
p5b = Page()
watch_issue_requests(p5b)
p5b.app_get("/api/issue/2?show=15")
p5b.app_get("/api/issue/2")  # app reopened: back to the default
route_issue(p5b, BASE, 2, add)
check("R1 latest request wins (no query)",
      p5b.gets == [BASE + "/api/issue/2"])

# R2: the handler never fetches, it fulfills the edited data
r = Route(BASE + "/api/issue/2")
h(r)
check("R2 no route.fetch() in the handler", not r.fetched)
check("R2 fulfilled with the edit applied",
      r.fulfilled == {"comments": [{"body": "c0"}, {"body": "new"}],
                      "total": 2})
check("R2 no extra GET per request", len(p.gets) == 1)

# R3: every poll starts from the prefetched data (no build-up)
r2 = Route(BASE + "/api/issue/2")
h(r2)
check("R3 second poll not stacked on the first",
      r2.fulfilled == r.fulfilled and r2.fulfilled is not r.fulfilled)

# R4: a URL that was not prefetched goes to the server unchanged
for u in (BASE + "/api/issue/2?show=15", BASE + "/api/issue/21"):
    r3 = Route(u)
    h(r3)
    check("R4 %s passed on, not faked" % u[len(BASE):],
          r3.fell_back and r3.fulfilled is None and not r3.fetched)

# R5: a failed GET stops the step with a clear error, routes nothing
p5 = Page(status=502)
try:
    route_issue(p5, BASE, 2, add)
    check("R5 failed GET raises", False)
except RuntimeError as e:
    check("R5 failed GET raises", "502" in str(e) and not p5.routes)

# R6: take-screenshots.py routes issue data only through route_issue
src = open(os.path.join(H, "take-screenshots.py")).read()
check("R6 no direct page.route on api/issue in take-screenshots.py",
      not re.search(r"page\.route\([^)]*api/issue", src))

# R7 (#1324): the live poll's ?watch=1 marker is not part of the query
pw = Page()
watch_issue_requests(pw)
pw.app_get("/api/issue/2")
pw.app_get("/api/issue/2?watch=1")  # 5 s poll after the open
hw = route_issue(pw, BASE, 2, add)
check("R7 marker not kept as the app's query", pw.gets == [BASE + "/api/issue/2"])
for u in (BASE + "/api/issue/2", BASE + "/api/issue/2?watch=1"):
    rw = Route(u)
    hw(rw)
    check("R7 %s answered from the prefetch" % u[len(BASE):],
          rw.fulfilled is not None and not rw.fell_back)
pw2 = Page()
watch_issue_requests(pw2)
pw2.app_get("/api/issue/2?watch=1&show=15")
route_issue(pw2, BASE, 2, add)
check("R7 show= kept next to the marker", pw2.gets == [BASE + "/api/issue/2?show=15"])

print("failed %d" % fails)
sys.exit(1 if fails else 0)
