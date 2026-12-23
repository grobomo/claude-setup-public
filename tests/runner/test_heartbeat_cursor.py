"""#2358: a new runner starts at the newest event and reads every new page."""
import os
import sys
import tempfile
import urllib.parse

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "runner"))
import heartbeat  # noqa: E402

EVENTS = []  # the hub stub's event log


def fake_call(sock, method, path, body=None, token="runner", timeout=5):
    if not path.startswith("/events"):
        return 404, None
    q = urllib.parse.parse_qs(urllib.parse.urlparse(path).query)
    after = int(q.get("after", ["0"])[0])
    limit = min(int(q.get("limit", ["100"])[0]), 1000)
    last = EVENTS[-1]["id"] if EVENTS else 0
    if limit == 0:
        return 200, {"events": [], "last_id": last}
    return 200, {"events": [e for e in EVENTS if e["id"] > after][:limit], "last_id": last}


heartbeat.call = fake_call


def ev(i, typ="message.sent"):
    return {"id": i, "type": typ, "at": i}


def new_hb(d):
    return heartbeat.Heartbeat("x", "t", "l", "task", 60, d)


bad = 0


def check(label, got, want):
    global bad
    print(("ok: " if got == want else "FAIL: ") + label + ("" if got == want else " got %r want %r" % (got, want)))
    bad += got != want


with tempfile.TemporaryDirectory() as d:
    EVENTS[:] = [ev(i) for i in range(1, 1001)]
    hb = new_hb(d)
    hb.follow()
    check("1000 old events: no bell", hb.bell["messages"], 0)
    check("cursor at newest", hb.after, 1000)
    EVENTS.append(ev(1001))
    hb.follow()
    check("new message rings once", hb.bell["messages"], 1)

with tempfile.TemporaryDirectory() as d:
    EVENTS[:] = [ev(i) for i in range(1, 11)]
    hb = new_hb(d)
    hb.follow()
    EVENTS.extend(ev(i) for i in range(11, 261))
    hb.follow()
    check("250 new events in one beat: all read", hb.bell["messages"], 250)
    check("cursor after 250", hb.after, 260)

with tempfile.TemporaryDirectory() as d:
    EVENTS[:] = [ev(i) for i in range(1, 201)]
    hb = new_hb(d)
    hb.after = 0
    hb.follow()
    check("exact multiple of the page: stops on the empty page", hb.bell["messages"], 200)

sys.exit(1 if bad else 0)
