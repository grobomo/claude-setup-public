"""#4240: every ROUTE line of a reply is queued; a promised later send
with no ROUTE line is caught."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "modules", "comms-app"))
import route_tags as r

two = ("Title: A\nDetails: a\nPriority: P3\nROUTE: new first\n"
       "Title: B\nDetails: b\nPriority: P3\nROUTE: #12 second\n")
assert r.parse_routes(two) == [("new", "first"), ("#12", "second")], r.parse_routes(two)
assert r.parse_routes("no tag here") == []
assert r.parse_routes("ROUTE: odd")[0][0] == "?"
assert r.promise_unsent("I sent the first. I will send the second in my next reply.", 0)
assert r.promise_unsent("Next reply I will file it.", 0)
assert not r.promise_unsent("I will send it next reply.\nROUTE: new x", 1)
assert not r.promise_unsent("Done, sent both.", 0)
calls = []
def fake(log, sid, t, w):
    calls.append((log, sid, t, w))
    return t
assert r.queue_routes(fake, "L", "S", r.parse_routes(two)) == "#12"
assert calls == [("L", "S", "new", "first"), ("L", "S", "#12", "second")], calls
assert r.queue_routes(lambda *a: "", "L", "S", [("new", "x")]) == ""
assert r.queue_routes(fake, "L", "S", []) == ""
print("ok")
