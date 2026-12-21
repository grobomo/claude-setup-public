#!/usr/bin/env python3
"""sync(): a done item POSTs /journal before /deadlines/ID/fire; a journal failure skips the fire (#1937)."""
import os, sys, tempfile, time

R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(R, "tools", "lib"))
_TMP = tempfile.TemporaryDirectory()
os.environ["STATE_DIR"] = _TMP.name
import deadline_hub as h  # noqa: E402

fails = 0


def ok(name, want, got):
    global fails
    if want == got:
        print("ok   " + name)
    else:
        print("FAIL %s: want %r got %r" % (name, want, got))
        fails += 1


def store(n):
    items = [{"id": i, "text": "t%d" % i, "when": time.time() + 60, "done": time.time(),
              "hub_id": "H%d" % i} for i in range(1, n + 1)]
    h.dp._save("deadlines.json", {"next": n + 1, "items": items})


def run(fail_journal_for=()):
    calls = []

    def fake(sock, method, path, body=None, key=None):
        calls.append((method, path, (body or {}).get("body", {}).get("deadline_id")))
        if path == "/journal" and body["body"]["deadline_id"] in fail_journal_for:
            raise h.HubError("POST /journal: HTTP 500")
        return {}
    h.call = fake
    h.sync("sock")
    return calls


store(1)
ok("journal then fire", [("POST", "/journal", "H1"), ("POST", "/deadlines/H1/fire", None)], run())

store(2)
c = run(fail_journal_for=("H1",))
ok("journal fail: no fire for H1", False, ("POST", "/deadlines/H1/fire", None) in c)
ok("journal fail: item 2 still journaled and fired",
   [("POST", "/journal", "H2"), ("POST", "/deadlines/H2/fire", None)], c[1:])
d = h.dp._load("deadlines.json", {})["items"]
ok("journal fail: H1 retried later", [None, True], [d[0].get("hub_fired"), d[1].get("hub_fired")])
ok("retry fires H1", [("POST", "/journal", "H1"), ("POST", "/deadlines/H1/fire", None)], run())

print("ALL OK" if not fails else "%d FAILED" % fails)
sys.exit(1 if fails else 0)
