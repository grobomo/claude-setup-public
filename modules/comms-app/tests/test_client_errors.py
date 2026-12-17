#!/usr/bin/env python3
"""test_client_errors.py: client_errors.py, the JS error log (#110).

Run: python3 -I test_client_errors.py
Prints PASS/FAIL lines and "failed N"; exit 1 on any failure.
"""
import atexit, shutil
import json, os, sys, tempfile


def _tmp():
    """A temp folder removed when the test ends (#1020)."""
    d = tempfile.mkdtemp()
    atexit.register(shutil.rmtree, d, True)
    return d


H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
import client_errors as ce  # noqa: E402

fails = 0


def check(name, ok):
    global fails
    print(("PASS  " if ok else "FAIL  ") + name)
    fails += 0 if ok else 1


def make(clock):
    d = _tmp()
    sent = []
    return d, sent, ce.ClientErrors(d, lambda t, b: sent.append((t, b)), clock=clock)


def good(**k):
    r = {"msg": "x is undefined", "src": "app.js", "line": 5, "col": 2, "stack": "s", "page": "/", "ua": "UA"}
    r.update(k)
    return r


def lines(d, n="client-errors.jsonl"):
    with open(os.path.join(d, n)) as f:
        return [json.loads(x) for x in f]


t = [1_800_000_000]
clock = lambda: t[0]  # noqa: E731

# bad bodies -> 400, nothing logged
d, sent, c = make(clock)
bad = [None, [], {}, good(msg=""), good(msg=5), good(line="3"), good(line=True), good(stack=["a"])]
check("bad bodies give 400", all(c.record("a", b)[0] == 400 for b in bad))
check("bad bodies write no log and no alert", not os.path.exists(os.path.join(d, "client-errors.jsonl")) and not sent)

# caps and control characters
code, _ = c.record("a", good(stack="x" * 5000, msg="a\x00b\x1b" + "m" * 500))
r = lines(d)[0]
check("stack cut to 2 KB, msg to 300, controls removed",
      code == 200 and len(r["stack"]) == 2048 and len(r["msg"]) == 300 and "\x00" not in r["msg"] and "\x1b" not in r["msg"])
check("record has client and time", r["client"] == "a" and r["time"] == t[0])

# #959: a fetch that failed is logged with its fields, and raises no alert
d, sent, c = make(clock)
ff = {"kind": "fetch-fail", "msg": "fetch failed: api/new", "url": "api/new", "start": 5, "ms": 90000, "online": 1, "ping": 0}
code, _ = c.record("a", ff)
r = lines(d)[0]
check("fetch-fail keeps kind, url, start, ms, online, ping",
      code == 200 and (r["kind"], r["url"], r["start"], r["ms"], r["online"], r["ping"]) == ("fetch-fail", "api/new", 5, 90000, 1, 0))
check("fetch-fail queues no alert", not sent)
check("fetch-fail with a bad field gives 400", c.record("a", dict(ff, ms="9"))[0] == 400 and c.record("a", dict(ff, ping=True))[0] == 400)
check("a plain error has no kind and still alerts", c.record("a", good())[0] == 200 and len(sent) == 1 and "kind" not in lines(d)[-1])

# the 11th error from one client in a minute is dropped
d, sent, c = make(clock)
codes = [c.record("a", good(line=i))[0] for i in range(11)]
check("11th error in a minute gives 429, 10 logged", codes == [200] * 10 + [429] and len(lines(d)) == 10)
check("another client is not limited", c.record("b", good())[0] == 200)
t[0] += 61
check("limit frees after the window", c.record("a", good())[0] == 200)

# rotation
d, sent, c = make(clock)
open(os.path.join(d, "client-errors.jsonl"), "w").write("x" * ce.LOG_MAX)
c.record("a", good())
check("full log rotates to .1, new log has one line",
      os.path.getsize(os.path.join(d, "client-errors.jsonl.1")) == ce.LOG_MAX and len(lines(d)) == 1)
check("log file is mode 600", oct(os.stat(os.path.join(d, "client-errors.jsonl")).st_mode & 0o777) == "0o600")

# alerts: same error twice -> one; new signature -> another; next day -> again
d, sent, c = make(clock)
c.record("a", good())
c.record("b", good())
check("same error twice gives one alert", len(sent) == 1 and len(lines(d)) == 2)
c.record("a", good(line=6))
check("new signature gives a new alert", len(sent) == 2)
t[0] += 86400
c.record("a", good())
check("same error the next day alerts again", len(sent) == 3)

# at most ALERTS_PER_DAY alerts a day
d, sent, c = make(clock)
t[0] += 86400
for i in range(8):
    c.record(f"c{i}", good(line=100 + i))
check("alerts capped per day", len(sent) == ce.ALERTS_PER_DAY and len(lines(d)) == 8)

# secretary down: the line is still logged, the next error retries
d = _tmp()
calls = []


def boom(t_, b_):
    calls.append(1)
    raise RuntimeError("down")


c = ce.ClientErrors(d, boom, clock=clock)
check("queue failure still returns 200 and logs", c.record("a", good())[0] == 200 and len(lines(d)) == 1)
c.record("b", good())
check("failed alert is retried on the next error", len(calls) == 2)

print("failed", fails)
sys.exit(1 if fails else 0)
