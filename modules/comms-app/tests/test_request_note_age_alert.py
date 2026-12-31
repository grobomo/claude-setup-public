"""Test: request items older than 1 h raise pain with their age (#4438)."""
import atexit, json, os, shutil, sqlite3, subprocess, sys, tempfile

R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..")
JOB = os.path.join(R, "modules", "clock", "user-jobs.d", "sticky-note-pain")
T = tempfile.mkdtemp()
atexit.register(shutil.rmtree, T, True)
sys.path.insert(0, os.path.join(R, "modules", "comms-app"))
import notes_chain as nc  # noqa: E402
fails = []


def check(name, ok, info=""):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)
        print("     ", info)


NOW = 1_800_000_000.0  # 2027-01-15T08:00:00Z
# id, status, created: 61 min open, 59 min open, 61 min but done
ROWS = [(1, "waiting", "2027-01-15T06:59:00Z"),
        (2, "waiting", "2027-01-15T07:01:00Z"),
        (3, "done", "2027-01-15T06:59:00Z")]
with open(os.path.join(T, "chat-watch.json"), "w") as f:
    json.dump({"s1": {"items": [1, 2, 3]}}, f)
db = sqlite3.connect(os.path.join(T, "secretary.db"))
db.execute("CREATE TABLE items (id INTEGER PRIMARY KEY, status TEXT, note TEXT, created TEXT)")
for i, st, cr in ROWS:
    db.execute("INSERT INTO items VALUES (?, ?, '', ?)", (i, st, cr))
db.commit()
db.close()
# no notes file (receptionist-notes) exists here: the job must still see the request (#4459)
nf = os.path.join(T, "receptionist-notes")
try:
    got = nc.notes(T)
except Exception as e:  # the missing-file guard in _read_all failed
    got = e
check("no notes file: notes() returns []", not os.path.exists(nf) and got == [], got)
LOG = os.path.join(T, "calls")
FAKE = os.path.join(T, "fake-pain-raise")
with open(FAKE, "w") as f:
    f.write('#!/bin/sh\necho "$@" >> "%s"\n' % LOG)
os.chmod(FAKE, 0o755)
env = dict(os.environ, STATE_DIR=T, PAIN_RAISE_CMD=FAKE, NOW=str(NOW), PAIN_RAISE="1")
p = subprocess.run([sys.executable, "-I", JOB], env=env, capture_output=True, text=True)
c = open(LOG).read().splitlines() if os.path.exists(LOG) else []
check("exit 0, one request-N call (the 61 min open request)", p.returncode == 0 and len(c) == 1 and sum("request-" in x for x in c) == 1, (p, c))
check("subject is request-1 and shows 61 min", bool(c) and "request-1" in c[0] and "61 min" in c[0], c)
check("59 min and answered raise nothing", not any("request-2" in x or "request-3" in x for x in c), c)
sys.exit(1 if fails else 0)
