"""#1917: a met deadline (done -> fire) must not ring the bell; an arrived one rings once."""
import os
import sys
import tempfile

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "runner"))
import heartbeat  # noqa: E402

JOURNAL = []
EVENTS = []


def fake_call(sock, method, path, body=None, token="runner", timeout=5):
    if path.startswith("/events?limit=0"):
        return 200, {"events": [], "last_id": 0}
    if path.startswith("/events"):
        return 200, {"events": EVENTS}
    if path.startswith("/journal"):
        return 200, {"entries": JOURNAL}
    return 404, None


heartbeat.call = fake_call


def rings(events, journal):
    EVENTS[:], JOURNAL[:] = events, journal
    with tempfile.TemporaryDirectory() as d:
        hb = heartbeat.Heartbeat("x", "t", "l", "task", 60, d)
        hb.follow()
        return hb.bell["bell"]


def fired(eid, did):
    return {"id": eid, "type": "deadline.fired", "at": 1, "data": {"deadline_id": did}}


met = {"type": "done", "task": "deadline", "body": {"deadline_id": "d1"}}
bad = 0
for label, got, want in (
    ("met deadline: no bell", rings([fired(5, "d1")], [met]), 0),
    ("arrived deadline: one bell", rings([fired(6, "d2")], [met]), 6),
    ("arrived, empty journal: one bell", rings([fired(7, "d3")], []), 7),
):
    print(("ok: " if got == want else "FAIL: ") + label)
    bad += got != want
sys.exit(1 if bad else 0)
