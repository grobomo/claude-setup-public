#!/usr/bin/env python3
"""test_relay_off_lock.py (#4297, review of #3855): the plain-word
rewrite of a relayed note (Haiku, up to 30 s) runs with WATCH_LOCK
released, so a slow rewrite does not stall other chats' polls.
(1) during the rewrite the lock is free; (2) the saved event ends
up with the plain text; (3) a failed rewrite keeps the raw note.
PASS/FAIL lines; exit 1 on any failure.
"""
import atexit
import importlib.util
import json
import os
import shutil
import sqlite3
import sys
import tempfile

H = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(H, ".."))
fails = []


def check(name, ok, got=None):
    print(("PASS  " if ok else "FAIL  ") + name
          + ("" if ok else "  got %r" % (got,)))
    if not ok:
        fails.append(name)


T = tempfile.mkdtemp(prefix="relay-lock-")
atexit.register(shutil.rmtree, T, True)
db = os.path.join(T, "sec.db")
os.environ.update(STATE_DIR=os.path.join(T, "st"), SECRETARY_DB=db,
                  COMMS_REPO="o/r", SCOPE_CMD="",
                  CLAUDE_BIN="/bin/false", BOARD="/bin/true",
                  FIREWALL_LOG=os.path.join(T, "fw.log"))
os.makedirs(os.environ["STATE_DIR"])
c = sqlite3.connect(db)
c.execute("CREATE TABLE items (id INTEGER, status TEXT, note TEXT,"
          " title TEXT, given_at TEXT, closed_at TEXT)")
c.execute("CREATE TABLE outbox (id INTEGER, issue INTEGER, repo TEXT,"
          " body TEXT, created TEXT)")
c.execute("INSERT INTO items VALUES (5, 'done', 'restic ok', 't',"
          " '', '2026-12-30T10:00:00Z')")
c.commit()
c.close()

p = os.path.join(H, "..", "serve-comms-app.py")
spec = importlib.util.spec_from_file_location("serve_comms_app", p)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
m.board = lambda *a, **k: {}

free = []


def slow_rewrite(prompt, note):
    ok = m.WATCH_LOCK.acquire(blocking=False)  # another chat's poll
    free.append(ok)
    if ok:
        m.WATCH_LOCK.release()
    return "The backup tool is fine."


m.relay_rewrite = slow_rewrite
m.watch_add("s1", 5, None)
ev = m.updates("s1")
check("1 lock free during rewrite", free == [True], free)
check("2 poll returns plain text",
      [e["text"] for e in ev] == ["Claude: The backup tool is fine."],
      ev)
saved = json.load(open(os.path.join(os.environ["STATE_DIR"],
                                    "chat-watch.json")))
check("2 saved event has plain text",
      saved["s1"]["events"][0]["text"]
      == "Claude: The backup tool is fine.", saved)


def bad_rewrite(prompt, note):
    raise RuntimeError("timeout")


m.relay_rewrite = bad_rewrite
c = sqlite3.connect(db)
c.execute("UPDATE items SET note='jsonl moved' WHERE id=5")
c.execute("UPDATE items SET status='deferred' WHERE id=5")
c.execute("UPDATE items SET status='done' WHERE id=5")
c.commit()
c.close()
m.watch_add("s2", 5, None)
ev = m.updates("s2")
check("3 failed rewrite keeps raw note",
      [e["text"] for e in ev] == ["Claude: jsonl moved"], ev)

print("failed %d" % len(fails))
sys.exit(1 if fails else 0)
