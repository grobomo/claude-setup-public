#!/usr/bin/env python3
"""test_comment_queue.py: a comment typed while GitHub is down is queued,
shown as queued, and posted exactly once, in order, when GitHub is back
(#1656). Runs the real HTTP handler of serve-comms-app.py with a fake
gh (no network, no GitHub).
Run: python3 -I test_comment_queue.py
Prints PASS/FAIL and "failed N".
"""
import atexit, shutil, http.server, importlib.util, json, os, tempfile, threading, urllib.request, urllib.error
H = os.path.dirname(os.path.abspath(__file__))
STATE = tempfile.mkdtemp(prefix="cq-state-")
atexit.register(shutil.rmtree, STATE, True)  # no temp left behind
os.environ["STATE_DIR"] = STATE
sp = importlib.util.spec_from_file_location("app", os.path.join(H, "..", "serve-comms-app.py"))
app = importlib.util.module_from_spec(sp)
sp.loader.exec_module(app)
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


up = [False]
posted = []  # (issue, body), what GitHub accepted
ERR = "HTTP 403: API rate limit exceeded"


def fake_gh(*a, data=None, status=False):
    if not up[0]:
        raise RuntimeError(ERR)
    if "POST" in a and "bad" in json.dumps(data):
        raise RuntimeError("HTTP 422: Validation Failed")
    if "POST" in a:
        posted.append((a[-1], data["body"]))
    return {}


app.gh = fake_gh
app.mark_answered = lambda n: None
app.audit = lambda *a, **k: None
app.record_recent = lambda *a, **k: None
app.issue_cached = lambda n, show=5: {"n": n, "title": "t", "url": "u", "comments": [], "ask": [],
                                      "total": 0, "q": [1, 1], "p": 2, "status": "Now"}
app.TOKEN = app.TOKEN or "tok"
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), app.H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
base = "http://127.0.0.1:%d" % srv.server_address[1]


def post(text, key, n=7):
    rq = urllib.request.Request(base + "/api/reply", json.dumps(
        {"n": n, "text": text, "key": key, "token": app.TOKEN}).encode(),
        {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(rq) as r:
            return r.status, json.load(r)
    except urllib.error.HTTPError as e:
        return e.code, json.load(e)


def issue(n=7):
    with urllib.request.urlopen(base + "/api/issue/%d" % n) as r:
        return json.load(r)


s, r = post("first", "k1")
check("GitHub down: answered 202 queued", s == 202 and r.get("queued") is True)
s, r = post("second", "k2")
check("second comment queued too", s == 202)
s, r = post("first", "k1")
check("same key sent again: not queued twice", len(app.comment_queue.pending(app.STATE)) == 2)
d = issue()
check("issue shows both as queued, in order, no tag", d.get("queued") == ["first", "second"])
check("nothing posted while down", posted == [])
check("app flush while down posts nothing and keeps the queue",
      app.flush_comments() == 0 and len(app.comment_queue.pending(app.STATE)) == 2)
up[0] = True
s, r = post("third", "k3")
check("back up: a new comment goes after the queued ones", s == 200 and not r.get("queued"))
check("each posted exactly once, in order",
      [b.split("] ", 1)[1] for _, b in posted] == ["first", "second", "third"])
check("queue empty, no queued shown", not app.comment_queue.pending(app.STATE) and "queued" not in issue())
s, r = post("first", "k1")
check("a retry of a posted key does not post again", len(posted) == 3)
check("a posted key is remembered after the queue emptied", app.comment_queue.seen(app.STATE, "k2"))
s, r = post("bad", "k9")
check("a real error (422) is refused, not queued", s == 502 and not app.comment_queue.pending(app.STATE))
up[0] = False
post("x1", "ka"); up[0] = True
app.flush_comments()
check("timer flush posts a queued comment", posted[-1][1].endswith("x1") and len(posted) == 4)
# #1656: flush() must not hold the lock while post() waits on GitHub
# (a gh call can time out): reads and new comments stay fast meanwhile.
cq = app.comment_queue
app.comment_queue.add(app.STATE, 7, "slow", "ks")
entered, release, res = threading.Event(), threading.Event(), []
def slow_post(n, body):
    if body != "slow":
        raise RuntimeError("GitHub down again")  # stops the flush
    entered.set(); release.wait(10)
t = threading.Thread(target=lambda: res.append(cq.flush(app.STATE, slow_post)))
t.start()
entered.wait(5)
got = []
def reader():
    got.append(len(cq.pending(app.STATE))); got.append(cq.seen(app.STATE, "ks"))
    cq.add(app.STATE, 7, "while flushing", "kw")
rt = threading.Thread(target=reader); rt.start(); rt.join(3)
check("pending/seen/add do not wait for a flush stuck in post()", not rt.is_alive() and got == [1, True])
check("a second flush while one runs does nothing", cq.flush(app.STATE, slow_post) == 0)
release.set(); t.join(5)
left = [e["body"] for e in cq.pending(app.STATE)]
check("flush kept the comment added while it posted", res == [1] and left == ["while flushing"])
cq.flush(app.STATE, lambda n, b: None)
# The client JS (key per tap, 202 shown as queued, bubble removed) is
# run in a real browser: take-screenshots.py comment_queued_send (CI,
# tools/check-comms-app-browser). No JS engine runs here.
print(f"failed {fails}")
raise SystemExit(1 if fails else 0)
