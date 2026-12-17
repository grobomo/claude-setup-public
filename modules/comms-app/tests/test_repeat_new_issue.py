#!/usr/bin/env python3
"""test_repeat_new_issue.py: a repeated new-issue id makes one issue (#959).

Unit: repeat_ids.RepeatIds. Server: the real handler on a free port with
a fake gh that counts issue creations: two POST /api/new with the same
"cid" -> one issue, the same number. Client: the page JS is checked as
text (no node here); the browser check in take-screenshots.py runs it.
Run: python3 -I test_repeat_new_issue.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, shutil
import json, os, re, socket, subprocess, sys, tempfile, threading, time, urllib.request


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import repeat_ids
SRC = os.path.join(H, "..", "serve-comms-app.py")
src = open(SRC).read()
fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


# --- unit
r = repeat_ids.RepeatIds(cap=3)
check("first claim owns", r.claim("aaaaaaaa") == (None, True))
r.done("aaaaaaaa", 7)
check("repeat returns the number", r.claim("aaaaaaaa") == (7, False))
check("another id is its own", r.claim("bbbbbbbb") == (None, True))
r.release("bbbbbbbb")
check("released id (creator failed) can be claimed again", r.claim("bbbbbbbb") == (None, True))
r.release("aaaaaaaa")
check("release keeps a finished issue", r.claim("aaaaaaaa") == (7, False))
check("a running first try: repeat times out without a number", r.claim("bbbbbbbb", 0.2) == (None, False))
got = []
t = threading.Thread(target=lambda: got.append(r.claim("bbbbbbbb", 5)))
t.start(); time.sleep(0.3); r.done("bbbbbbbb", 9); t.join()
check("a repeat that waits gets the number when the first finishes", got == [(9, False)])
r.claim("c1111111"); r.claim("c2222222"); r.claim("c3333333")
check("cap drops the oldest", len(r.d) == 3)
check("id shape", repeat_ids.ID.fullmatch("kx3j9-AB_z") and not repeat_ids.ID.fullmatch("short") and not repeat_ids.ID.fullmatch("a b c d e f g"))

# --- client (text)
i = src.index('g("ncreate").onclick=')
nc = src[i:src.index("SKETCH_PAGE", i)]
check("ncreate sends a client-made cid", "cid:cid" in nc and "var L=NP.slice(),cid=" in nc)
check("ncreate retries once with the same cid", "function go(k)" in nc and "if(k)throw w" in nc and "return go(1)" in nc and "go(0)" in nc)
i = src.index("window.tfetch=")
tf = src[i:src.index("window.picShrink=", i)]
check("timeout with no ping through says could not reach", "dead=!ok&&window.PTRY>=s" in tf and "dead?window.NOREACH_TEXT:window.TIMEOUT_TEXT" in tf)
check("the unreachable text", 'NOREACH_TEXT="could not reach the server (check your connection)"' in src)
check("tfetch records every failure", "window.noteFail(u,s," in tf)
i = src.index("function active(){")
act = src[i:src.index("function live()", i)]
check("the ping notes try and success times", "window.PTRY=Date.now()" in act and "window.POK=Date.now()" in act)
check("a working ping sends the kept failures", "window.flushFails" in act and "if(r.ok)" in act)

# --- server
d = _tmp()
gh = os.path.join(d, "gh")
cnt = os.path.join(d, "count")
open(gh, "w").write('#!/bin/sh\ncase "$*" in *labels*) echo \'[{"name":"project:x"}]\';;\n'
                    '*"-X POST"*) cat >/dev/null; sleep ${GH_NAP:-0}; echo x >> %s; echo \'{"number":42}\';;\n*) echo \'{}\';; esac\n' % cnt)
os.chmod(gh, 0o755)
s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
env = dict(os.environ, GH=gh, GH_NAP="2", STATE_DIR=os.path.join(d, "st"), COMMS_REPO="o/r", BIND="127.0.0.1",
           PORT=str(port), COMMS_PEOPLE="127.0.0.1=user1", COMMS_LIVE_DIR=os.path.join(d, "live"))
p = subprocess.Popen([sys.executable, "-I", SRC], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
U = "http://127.0.0.1:%d" % port


def post(path, body):
    req = urllib.request.Request(U + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
    try:
        return 200, json.loads(urllib.request.urlopen(req, timeout=30).read())
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}")


def made():
    return len(open(cnt).read().split()) if os.path.exists(cnt) else 0


try:
    page = ""
    for _ in range(30):
        try:
            page = urllib.request.urlopen(U + "/", timeout=3).read().decode()
            break
        except Exception:
            time.sleep(0.3)
    m = re.search(r'data-token="([^"]*)"', page)
    tok = m.group(1) if m else ""
    new = {"title": "t", "prio": "Auto", "project": "project:x", "body": "b", "token": tok}
    c1, r1 = post("/api/new", dict(new, cid="id-one-aaaa"))
    c2, r2 = post("/api/new", dict(new, cid="id-one-aaaa"))
    check("two POSTs with one cid: both 200, same number", c1 == c2 == 200 and r1["n"] == r2["n"] == 42)
    check("two POSTs with one cid: ONE issue made", made() == 1)
    check("the repeat says so", r2.get("repeat") is True and "repeat" not in r1)
    post("/api/new", dict(new, cid="id-two-bbbb"))
    check("a different cid makes another issue", made() == 2)
    post("/api/new", new); post("/api/new", new)
    check("no cid: no dedupe (old clients)", made() == 4)
    # the retry arrives while the first try is still running (gh sleeps 2 s)
    out = []
    t = threading.Thread(target=lambda: out.append(post("/api/new", dict(new, cid="id-three-cccc"))))
    t.start(); time.sleep(0.8)
    c3, r3 = post("/api/new", dict(new, cid="id-three-cccc"))
    t.join()
    check("a retry during the first try waits and gets its number", c3 == 200 and r3["n"] == 42 and made() == 5)
    # a fetch-fail report goes to the log without an alert
    c, _ = post("/api/client-error", {"token": tok, "kind": "fetch-fail", "msg": "fetch failed: api/new", "url": "api/new",
                                      "start": 1000, "ms": 90000, "online": 1, "ping": 0})
    log = os.path.join(d, "st", "client-errors.jsonl")
    rec = json.loads(open(log).read().splitlines()[-1]) if os.path.exists(log) else {}
    check("fetch-fail report is logged with its fields", c == 200 and rec.get("kind") == "fetch-fail" and rec.get("ms") == 90000 and rec.get("ping") == 0)
finally:
    p.kill()
print("failed", fails)
sys.exit(1 if fails else 0)
