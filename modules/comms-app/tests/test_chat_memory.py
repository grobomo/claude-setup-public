"""chat_memory.search: live + rotated files, newest first, bad lines skipped (#4259)."""
import json, os, sys, tempfile, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import chat_memory

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


def row(at, q, a):
    return json.dumps({"at": at, "q": q, "a": a}) + "\n"


with tempfile.TemporaryDirectory() as st:
    def w(name, text, age):
        p = os.path.join(st, name)
        with open(p, "w") as f:
            f.write(text)
        t = time.time() - age
        os.utime(p, (t, t))
    w("receptionist-chats.jsonl.2", row("2026-11-01 10:00:00 UTC", "old pelican question", "x"), 300)
    w("receptionist-chats.jsonl.1", row("2026-12-01 10:00:00 UTC", "q", "a pelican answer")
      + "not json\n[1,2]\n\n", 200)
    w("receptionist-chats.jsonl", row("2026-12-20 10:00:00 UTC", "Pelican today", "yes")
      + "{broken\n" + row("2026-12-21 10:00:00 UTC", "other", "none"), 0)
    r = chat_memory.search(st, "pelican")
    check("finds in all three files", len(r) == 3)
    check("rotated-off keyword found", any(x["q"].startswith("old pelican") for x in r))
    check("live keyword found", any(x["q"] == "Pelican today" for x in r))
    check("newest first", [x["time"][:10] for x in r] == ["2026-12-20", "2026-12-01", "2026-11-01"])
    check("result keys", set(r[0]) == {"q", "a", "time"})
    check("limit", len(chat_memory.search(st, "pelican", 2)) == 2)
    check("all words must match", len(chat_memory.search(st, "pelican today")) == 1)
    check("no match", chat_memory.search(st, "zebra") == [])
    check("empty query", chat_memory.search(st, "  ") == [])
    check("bad limit", chat_memory.search(st, "pelican", 0) == [])
with tempfile.TemporaryDirectory() as st:
    check("empty dir", chat_memory.search(st, "x") == [])
check("missing dir", chat_memory.search("/nonexistent-dir-4259", "x") == [])
sys.exit(1 if fails else 0)
