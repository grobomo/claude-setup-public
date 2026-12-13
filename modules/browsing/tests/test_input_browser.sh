#!/bin/sh
# Tests for input-browser.py (#187 login view): fake page,
# no browser. Includes a secret-leak check: the typed text
# must not reach the log, stdout or stderr.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
exec python3 -I - "$D" "$T" <<'PY'
import importlib.util, io, json, os, subprocess, sys
d, t = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location(
    "ib", os.path.join(d, "input-browser.py"))
ib = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ib)
LOG = os.path.join(t, "a.log")
LIVE = os.path.join(t, "live")
os.makedirs(LIVE)
fails = 0
SECRET = "S3cr3t-sentinel-ZQX"

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

def meta(**m):
    base = {"url": "https://a.example/login", "deviceWidth": 400,
            "deviceHeight": 800, "offsetTop": 0}
    base.update(m)
    with open(os.path.join(LIVE, "live.json"), "w") as f:
        json.dump(base, f)

class Fake:
    def __init__(s, url="https://a.example/login", field="password",
                 fail=None):
        s.u, s.field, s.calls, s.fail = url, field, [], fail
    def call(s, m, **p):
        if s.fail:
            raise RuntimeError(f"{m}: echo {p}")
        s.calls.append((m, p))
        return {}
    def js(s, e):
        if e == "location.href":
            return s.u
        if "activeElement" in e:
            return s.field
        if "elementFromPoint" in e:
            return "Sign in"
        return ""
    def url(s):
        return s.u

def run(req, page=None):
    p = page or Fake()
    rc, msg = ib.handle(req, page_fn=lambda: p, logf=LOG, live=LIVE)
    return rc, msg, p

def last():
    with open(LOG) as f:
        return json.loads(f.read().splitlines()[-1])

A = "10.8.0.2"
meta()
U = "https://a.example/login"

# address rule
for bad in ["", "127.0.0.1", "::1", "::ffff:127.0.0.1", "0.0.0.0",
            "junk"]:
    rc, _, p = run({"do": "tap", "addr": bad, "fx": .5, "fy": .5,
                    "url": U})
    check(f"addr {bad!r} refused (3), nothing sent",
          rc == 3 and not p.calls)
check("refusal logged with actor user",
      last()["result"] == "refused" and last()["actor"] == "user")
rc, _, _ = run({"do": "tap", "addr": "::ffff:10.8.0.2", "fx": .5,
                "fy": .5, "url": U})
check("v4-mapped VPN address accepted", rc == 0)

# tap mapping
rc, _, p = run({"do": "tap", "addr": A, "fx": .25, "fy": .5, "url": U})
ev = [x for m, x in p.calls if m == "Input.dispatchMouseEvent"]
check("tap: press+release at 100,400 css px", rc == 0 and
      [e["type"] for e in ev] == ["mousePressed", "mouseReleased"]
      and all((e["x"], e["y"]) == (100, 400) for e in ev))
e = last()
check("tap logged: actor, addr, x/y, label", e["actor"] == "user"
      and e["addr"] == A and (e["x"], e["y"]) == (100, 400)
      and e["label"] == "Sign in" and e["action"] == "user-tap")
meta(deviceWidth=390, deviceHeight=700, offsetTop=50)
rc, _, p = run({"do": "tap", "addr": A, "fx": 1, "fy": 1, "url": U})
ev = [x for m, x in p.calls if m == "Input.dispatchMouseEvent"]
check("tap uses frame size + offsetTop", ev[0]["x"] == 390
      and ev[0]["y"] == 650)
rc, _, p = run({"do": "tap", "addr": A, "fx": .5, "fy": .01, "url": U})
check("tap above the page (in offsetTop) rejected", rc == 2
      and not p.calls)
meta()
for fx in [-0.1, 1.01, "0.5", None, True]:
    rc, _, p = run({"do": "tap", "addr": A, "fx": fx, "fy": .5,
                    "url": U})
    check(f"fx {fx!r} rejected (2)", rc == 2 and not p.calls)
rc, msg, p = run({"do": "tap", "addr": A, "fx": .5, "fy": .5,
                  "url": "https://a.example/old"})
check("tap on an old page: 4, nothing sent", rc == 4
      and not p.calls and last()["result"] == "stale")
os.remove(os.path.join(LIVE, "live.json"))
rc, _, p = run({"do": "tap", "addr": A, "fx": .5, "fy": .5, "url": U})
check("no frame metadata: error 2", rc == 2 and not p.calls)
meta()

# keys
rc, msg, p = run({"do": "keys", "addr": A, "text": SECRET})
check("text: insertText once", rc == 0 and p.calls ==
      [("Input.insertText", {"text": SECRET})])
e = last()
check("text logged as length only", e["chars"] == len(SECRET)
      and SECRET not in json.dumps(e) and e["field"] == "password")
rc, _, p = run({"do": "keys", "addr": A, "text": "Grüße ☃"})
check("non-ASCII text passed as is", rc == 0 and
      p.calls[0][1]["text"] == "Grüße ☃")
rc, _, p = run({"do": "keys", "addr": A, "text": "x" * 501})
check("501 chars rejected", rc == 2 and not p.calls)
rc, _, p = run({"do": "keys", "addr": A, "text": ""})
check("empty text rejected", rc == 2 and not p.calls)
rc, _, p = run({"do": "keys", "addr": A, "key": "Enter"})
ev = [x for m, x in p.calls if m == "Input.dispatchKeyEvent"]
check("Enter: keyDown+keyUp, code 13", rc == 0 and
      [x["type"] for x in ev] == ["keyDown", "keyUp"]
      and ev[0]["windowsVirtualKeyCode"] == 13)
rc, _, p = run({"do": "keys", "addr": A, "key": "Delete"})
check("unknown key rejected", rc == 2 and not p.calls)
rc, _, p = run({"do": "nope", "addr": A})
check("unknown action rejected", rc == 2)
rc, _, p = run(["keys"])
check("non-object request rejected", rc == 2)

# leak check: browser error that echoes params
rc, msg, _ = run({"do": "keys", "addr": A, "text": SECRET},
                 Fake(fail=True))
check("browser error: rc 2, message has no text", rc == 2
      and SECRET not in msg)
log_text = open(LOG).read()
check("log never holds the typed text", SECRET not in log_text)

# whole program: stdin in, nothing on argv, no leak on out/err
env = dict(os.environ, BROWSER_LOG=LOG, BROWSER_LIVE_DIR=LIVE,
           CDP="http://127.0.0.1:9")
r = subprocess.run([sys.executable, "-I",
                    os.path.join(d, "input-browser.py")],
                   input=json.dumps({"do": "keys", "addr": A,
                                     "text": SECRET}),
                   capture_output=True, text=True, env=env)
check("cli: no browser -> rc 2, no leak", r.returncode == 2
      and SECRET not in r.stdout + r.stderr
      and SECRET not in open(LOG).read())
r = subprocess.run([sys.executable, "-I",
                    os.path.join(d, "input-browser.py")],
                   input="{bad", capture_output=True, text=True,
                   env=env)
check("cli: bad json -> 2", r.returncode == 2)
print("failed", fails)
sys.exit(1 if fails else 0)
PY
