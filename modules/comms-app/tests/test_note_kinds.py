"""Test: one tracking record, kind question or request (#4286)."""
import atexit, json, os, shutil, sqlite3, sys, tempfile, time

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
sys.path.insert(0, R)
import notes_chain as nc  # noqa: E402
import note_case_watch as w  # noqa: E402

T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
fails = []


def check(name, ok, info=""):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)
        print("     ", info)


NOW = 1_800_000_000.0
real = time.time
time.time = lambda: NOW - 2 * 3600
qid = nc.add(T, "when is the backup?")
time.time = real
with open(os.path.join(T, nc.WATCH), "w") as f:
    json.dump({"s1": {"items": [qid]}}, f)  # same id as the note
db = sqlite3.connect(os.path.join(T, "secretary.db"))
db.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, status TEXT,"
           " note TEXT, created TEXT)")
db.execute("INSERT INTO items VALUES (?, 'waiting', '', ?)",
           (qid, "2027-01-15T06:00:00Z"))  # NOW - 2 h
db.commit()
cards = {}


def kinds():
    return {i["kind"]: i for i in nc.items(T, NOW, case_open=lambda c: cards.get(c, False))}


k = kinds()
check("two items, one per kind", sorted(k) == ["question", "request"], k)
check("question open, request open (not filed)",
      k["question"]["status"] == "open" and k["request"]["status"] == "open", k)
calls = []
w.raise_overdue(nc.items(T, NOW), NOW, lambda s, e: calls.append(s))
check("past 1 h: exactly one pain per item",
      sorted(calls) == ["note-%d" % qid, "request-%d" % qid], calls)
calls = []
w.raise_overdue(nc.items(T, NOW - 1.5 * 3600), NOW - 1.5 * 3600,
                lambda s, e: calls.append(s))
check("under 1 h: no pain", calls == [], calls)

db.execute("UPDATE items SET status='done', note='filed as new card #77'")
db.commit()
cards[77] = True
k = kinds()
check("filed: request links card 77, still open",
      k["request"]["case"] == 77 and k["request"]["status"] == "open", k)
time.time = lambda: NOW
nc.answer(T, qid, "Sunday 02:00")
time.time = real
k = kinds()
check("answered question closes, request stays open",
      k["question"]["status"] == "answered" and k["request"]["status"] == "open", k)
cards[77] = False
k = kinds()
check("card 77 closed: request closed", k["request"]["status"] == "closed", k)
calls = []
w.raise_overdue(nc.items(T, NOW, case_open=cards.get), NOW, lambda s, e: calls.append(s))
check("all closed: no pain", calls == [], calls)
check("no watch file: no requests", nc.requests(os.path.join(T, "x")) == [])
sys.exit(1 if fails else 0)
