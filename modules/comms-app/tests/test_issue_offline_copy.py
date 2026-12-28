#!/usr/bin/env python3
"""test_issue_offline_copy.py: a failed GitHub read (rate limit)
serves the last good copy marked "stale", and with no copy the app
shows a clear message, never "undefined" (#1632).
Run: python3 -I test_issue_offline_copy.py
Prints PASS/FAIL and "failed N".
"""
import importlib.util, os, re
H = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


RL = "gh: API rate limit exceeded for user"
up = [True]


def fake_issue(n, show=5):
    if not up[0]:
        raise RuntimeError(RL)
    return {"n": n, "title": "good title", "url": "u", "comments": [{"body": "hi"}]}


app.issue = fake_issue
app.PREFETCH_ON = False
d = app.issue_cached(7)
check("good read has no stale mark", "stale" not in d)
app.ISSUE_CACHE.clear()  # what any write (gh -X) does
up[0] = False
d = app.issue_cached(7)
check("rate limit: last good title kept", d.get("title") == "good title")
check("rate limit: last good comments kept", d.get("comments") == [{"body": "hi"}])
check("rate limit: marked stale with time",
      bool(re.fullmatch(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ", (d.get("stale") or {}).get("at", ""))))
check("stale copy is not cached as fresh", "stale" not in app.LAST_GOOD[(7, 5)]["d"])
try:
    app.issue_cached(8)
    check("no copy: error raised (route answers 502)", False)
except RuntimeError as e:
    check("no copy: error raised (route answers 502)", "rate limit" in str(e))
up[0] = True
app.ISSUE_CACHE.clear()
check("back online: fresh copy, no mark", "stale" not in app.issue_cached(7))

# #1656: the same through the real HTTP route: GitHub down -> the page
# gets the cached copy plus the warning data; never an empty reply.
import http.server, json, threading, urllib.request, urllib.error
app.record_recent = lambda *a, **k: None
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), app.H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
url = "http://127.0.0.1:%d/api/issue/" % srv.server_address[1]
up[0] = True
app.ISSUE_CACHE.clear()
json.load(urllib.request.urlopen(url + "7"))  # a good read fills the copy
app.ISSUE_CACHE.clear()
up[0] = False
r = json.load(urllib.request.urlopen(url + "7"))
check("route, GitHub down: cached title and comments served", r.get("title") == "good title" and r.get("comments") == [{"body": "hi"}])
check("route, GitHub down: stale warning data present", bool((r.get("stale") or {}).get("at")))
try:
    urllib.request.urlopen(url + "9")
    check("route, no copy: 502 with error and GitHub link", False)
except urllib.error.HTTPError as e:
    j = json.load(e)
    check("route, no copy: 502 with error and GitHub link", e.code == 502 and "rate limit" in j["error"] and j["url"].endswith("/issues/9"))

src = open(os.path.join(H, "..", "serve-comms-app.py"), encoding="utf-8").read()
i = src.index("function open_(n,t,st){")
body = src[i:src.index("\n$(\"scr\").addEventListener", i)]
g, t = body.find("if(!d.title||!Array.isArray(d.comments))"), body.find('"#"+d.n+" "+d.title')
check("client: error reply guarded before the title is drawn", 0 <= g < t)
check("client: stale warning text", "GitHub not reachable, showing copy from" in body)
check("client: rate-limit message", 'function offMsg(e){return "Could not load from GitHub"' in src)
check("route: 502 carries the GitHub link", '"url": f"https://github.com/{REPO}/issues/' in src)
print(f"failed {fails}")
raise SystemExit(1 if fails else 0)
