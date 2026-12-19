"""Route /api/issue/N from one fetch made before page.route (#378).

Used by take-screenshots.py. A route handler that calls route.fetch()
blocks until the server answers; if the test unroutes, reloads or the
app re-polls meanwhile, the late route.fulfill() fails with "Route is
already handled!" (rare CI flake, run 49291787379, PR 139). Here the
JSON is fetched once, up front, and the handler only edits a copy and
fulfills: it never waits on the network.

The app keeps its ?show= count in a closure (app JS is one IIFE), so
it cannot be read with page.evaluate; watch_issue_requests(page)
records the query of each /api/issue/N request the app sends instead.
"""
import copy, re
from urllib.parse import parse_qsl, urlencode, urlsplit

_seen = {}  # id(page) -> {issue number: last query string the app sent}
_ISSUE = re.compile(r"/api/issue/(\d+)$")


def _q(query):
    """The query without the ?watch=1 marker (#1324): the live poll adds
    it, but it does not change the data, so it must not decide which
    requests the route answers."""
    return urlencode([(k, v) for k, v in parse_qsl(query) if k != "watch"])


def watch_issue_requests(page):
    """Call once per page, before the app opens an issue: remembers the
    query of the app's last request for each /api/issue/N."""
    last = _seen.setdefault(id(page), {})

    def on_request(req):
        u = urlsplit(req.url)
        m = _ISSUE.search(u.path)
        if m:
            last[int(m.group(1))] = _q(u.query)
    page.on("request", on_request)


def route_issue(page, base, n, edit):
    """Fetch issue N (with the query of the app's last request for it,
    see watch_issue_requests; none seen: no query) once, then route
    "**/api/issue/N*": each request gets a fresh deep copy, passed
    through edit(d), then fulfilled. A request for another URL (other
    ?show=) goes to the server unchanged. Returns the handler, for
    page.unroute(glob, handler)."""
    q = _seen.get(id(page), {}).get(n, "")
    path = "/api/issue/%d" % n + ("?" + q if q else "")
    r = page.request.get(base + path)
    if not r.ok:
        raise RuntimeError("#378 GET %s: %s" % (path, r.status))
    d0 = r.json()
    want = urlsplit(base + path)

    def handler(route):
        u = urlsplit(route.request.url)
        if (u.path, _q(u.query)) != (want.path, want.query):
            print("NOTE #378: %s not prefetched, passed on"
                  % route.request.url)
            route.fallback()
            return
        d = copy.deepcopy(d0)  # every poll starts from the same data
        edit(d)
        route.fulfill(json=d)
    page.route("**/api/issue/%d*" % n, handler)
    return handler
