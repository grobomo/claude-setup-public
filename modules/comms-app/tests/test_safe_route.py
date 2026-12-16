#!/usr/bin/env python3
"""test_safe_route.py: lib/safe_route.py with a fake Page (#378).

No browser needed. Run: python3 -I test_safe_route.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import os, re, sys
H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, "lib"))
import safe_route  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


class FakePage:
    def __init__(self):
        self.routes = []

    def route(self, url, handler):
        self.routes.append((url, handler))

    def unroute(self, url, handler=None):
        self.routes = [r for r in self.routes
                       if not (r[0] == url and handler in (None, r[1]))]


class Req:
    url = "http://x/api/list"


class Route:
    request = Req()


safe_route.install(FakePage)
safe_route.install(FakePage)  # idempotent: no double wrapping
p = FakePage()


def late(r):
    raise Exception("Route.fulfill: Route is already handled!")


def other(r):
    raise Exception("boom")


p.route("**/a", late)
p.route("**/b", other)
try:
    p.routes[0][1](Route())
    check("S1 already-handled swallowed", True)
except Exception:
    check("S1 already-handled swallowed", False)
try:
    p.routes[1][1](Route())
    check("S2 other errors propagate", False)
except Exception as e:
    check("S2 other errors propagate", "boom" in str(e))
check("S3 install twice wraps once", len(p.routes) == 2)
p.unroute("**/a", late)
check("S4 unroute with the original handler works",
      [u for u, _ in p.routes] == ["**/b"])
p.unroute("**/b")
check("S5 unroute without handler works", p.routes == [])

# S6 guard: take-screenshots.py installs the patch before any route
src = open(os.path.join(H, "take-screenshots.py")).read()
i = src.find("safe_route.install(Page)")
j = src.find("page.route(")
check("S6 take-screenshots.py installs safe_route before page.route",
      0 <= i < j)
# S7 guard: no route made on a context or via a Playwright object
# other than a Page (those would bypass the patch)
check("S7 no ctx.route / context.route bypass",
      not re.search(r"\b(ctx|context|browser)\.route\(", src))

print("failed %d" % fails)
sys.exit(1 if fails else 0)
