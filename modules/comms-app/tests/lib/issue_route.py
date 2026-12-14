"""Route /api/issue/N from one fetch made before page.route (#378).

Used by take-screenshots.py. A route handler that calls route.fetch()
blocks until the server answers; if the test unroutes, reloads or the
app re-polls meanwhile, the late route.fulfill() fails with "Route is
already handled!" (rare CI flake, run 49291787379, PR 139). Here the
JSON is fetched once, up front, and the handler only edits a copy and
fulfills: it never waits on the network.
"""
import copy
from urllib.parse import urlsplit


def route_issue(page, base, n, edit):
    """Fetch issue N (with the app's current ?show=) once, then route
    "**/api/issue/N*": each request gets a fresh deep copy, passed
    through edit(d), then fulfilled. A request for another URL (other
    ?show=) goes to the server unchanged. Returns the handler, for
    page.unroute(glob, handler)."""
    show = page.evaluate("SHOW")  # app.js global, same query as the app
    path = "/api/issue/%d" % n + ("?show=%d" % show if show > 5 else "")
    r = page.request.get(base + path)
    if not r.ok:
        raise RuntimeError("#378 GET %s: %s" % (path, r.status))
    d0 = r.json()
    want = urlsplit(base + path)

    def handler(route):
        u = urlsplit(route.request.url)
        if (u.path, u.query) != (want.path, want.query):
            print("NOTE #378: %s not prefetched, passed on"
                  % route.request.url)
            route.fallback()
            return
        d = copy.deepcopy(d0)  # every poll starts from the same data
        edit(d)
        route.fulfill(json=d)
    page.route("**/api/issue/%d*" % n, handler)
    return handler
