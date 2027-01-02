#!/usr/bin/env python3
"""test_open_asks_route.py: the Open asks page and api/open-asks (#5117).

Starts serve-comms-app.py on a free port against a fake gh with 3 open
asks, one ok|problem test prompt and one plain status note. Checks: the
api lists exactly the 3 asks (oldest first, with summary, buttons, age),
the page serves, an answer tap (POST api/reply) posts exactly one comment
on the right card, and 0 asks gives an empty list.
Run: python3 -I test_open_asks_route.py   Prints PASS/FAIL and "failed N".
"""
import atexit, json, os, shutil, socket, subprocess, sys, tempfile, time
import urllib.request

H = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(H, "..", "serve-comms-app.py")
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


FAKE = r'''#!/usr/bin/env python3
import json, os, re, sys
a = sys.argv[2:]
if "-X" in a:
    body = json.load(sys.stdin) if "--input" in a else {}
    open(os.environ["POSTED"], "a").write(json.dumps([a[a.index("-X") + 2], body]) + "\n")
    print("{}"); sys.exit(0)
p = a[0]
def c(n, body, at, i):
    return {"id": i, "body": body, "created_at": at, "issue_url": "https://x/o/r/issues/%d" % n}
ASKS = os.environ.get("ASKS") == "1"
Q = {1: ("[claude] Which color for the button? It blocks the release.", "red|blue", "2027-01-01T10:00:00Z"),
     2: ("[claude] Ship now or wait a day?", "ship|wait", "2027-01-01T09:00:00Z"),
     3: ("[claude] Run the gsu plan?", "yes|no", "2027-01-01T11:00:00Z")}
cm = {}
for n, (t, o, at) in Q.items():
    if ASKS:
        cm[n] = [c(n, t + "\n<!-- ask: %s -->" % o + ("\n<!-- ask-kind: approval -->" if n == 3 else ""), at, n)]
cm[4] = [c(4, "[claude] Tested it. <!-- ask: ok|problem -->", "2027-01-01T08:00:00Z", 4)]
cm[5] = [c(5, "[claude] Just a status note.", "2027-01-01T08:00:00Z", 5)]
if p.startswith("repos/o/r/issues/comments"):
    print(json.dumps([x for n in sorted(cm) for x in cm[n]][::-1]))
elif re.match(r"repos/o/r/issues/(\d+)/comments", p):
    print(json.dumps(cm.get(int(re.match(r"repos/o/r/issues/(\d+)/", p)[1]), [])))
elif p.startswith("repos/o/r/issues?"):
    print(json.dumps([{"number": n, "title": "Card %d" % n, "body": "", "labels": [], "state": "open",
                       "comments": len(cm[n]), "id": n, "created_at": "2027-01-01T00:00:00Z",
                       "updated_at": "2027-01-01T12:00:00Z", "user": {"login": "x"}} for n in cm]))
else:
    print("{}")
'''


def start(asks):
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    gh = os.path.join(d, "gh")
    open(gh, "w").write(FAKE)
    os.chmod(gh, 0o755)
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    posted = os.path.join(d, "posted")
    env = dict(os.environ, GH=gh, STATE_DIR=os.path.join(d, "st"), COMMS_REPO="o/r",
               BIND="127.0.0.1", PORT=str(port), COMMS_PEOPLE="127.0.0.1=user1",
               COMMS_LIVE_DIR=os.path.join(d, "live"), POSTED=posted, ASKS="1" if asks else "0")
    p = subprocess.Popen([sys.executable, "-I", SRC], env=env,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return p, "http://127.0.0.1:%d" % port, posted


def get(u, path):
    for _ in range(40):
        try:
            r = urllib.request.urlopen(u + path, timeout=10)
            return r.status, r.read().decode()
        except urllib.error.HTTPError as e:
            return e.code, ""
        except OSError:
            time.sleep(0.3)
    return 0, ""


def post(u, path, obj):
    rq = urllib.request.Request(u + path, json.dumps(obj).encode(), {"Content-Type": "application/json"})
    try:
        return urllib.request.urlopen(rq, timeout=10).status
    except urllib.error.HTTPError as e:
        return e.code


p, u, posted = start(True)
try:
    c, body = get(u, "/api/open-asks?fresh=1")
    a = json.loads(body)["asks"] if c == 200 else []
    check("api/open-asks 200", c == 200)
    check("3 open asks (test prompt and status note not listed)", [x["n"] for x in a] == [2, 1, 3])
    check("oldest first", [x["age"] for x in a] == sorted((x["age"] for x in a), reverse=True))
    one = {x["n"]: x for x in a}
    check("buttons of card 1", one.get(1, {}).get("buttons", [])[:2] == ["red", "blue"])
    check("summary has no marker or tag", one.get(1, {}).get("summary", "x").startswith("Which color")
          and "<!--" not in one[1]["summary"] and "[claude]" not in one[1]["summary"])
    check("kind approval vs decision", one.get(3, {}).get("kind") == "approval" and one.get(1, {}).get("kind") == "decision")
    check("title from the card", one.get(2, {}).get("title") == "Card 2")
    c, html_ = get(u, "/open-asks")
    check("page serves with its script", c == 200 and "open-asks.js" in html_ and 'id="oalist"' in html_)
    c, js = get(u, "/open-asks.js")
    check("script serves", c == 200 and "api/open-asks" in js and "api/reply" in js)
    c, chat = get(u, "/chat")
    check("chat prefills from ?ask=", "ask=" in get(u, "/chat.js")[1])
    check("list links to the page", 'href="open-asks"' in get(u, "/")[1])
    open(posted, "w").close()
    tok = html_.split('data-token="')[1].split('"')[0]
    code = post(u, "/api/reply", {"n": 2, "text": "ship", "token": tok})
    time.sleep(0.5)
    lines = [json.loads(x) for x in open(posted).read().splitlines() if "issues/2/comments" in x]
    check("tap posts one comment on card 2", code == 200 and len(lines) == 1 and "ship" in lines[0][1].get("body", ""))
    others = [x for x in open(posted).read().splitlines() if "issues/2/comments" not in x and "/comments" in x]
    check("no comment on other cards", not others)
finally:
    p.terminate()
    p.wait(10)

p, u, posted = start(False)
try:
    c, body = get(u, "/api/open-asks")
    check("0 asks: empty list (status note and ok|problem only)", c == 200 and json.loads(body)["asks"] == [])
finally:
    p.terminate()
    p.wait(10)

if __name__ == "__main__":
    print(f"failed {fails}")
    sys.exit(1 if fails else 0)
