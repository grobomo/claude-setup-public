"""Test helper (#1767): write events through the Store, print each acked id.
Usage: hub_writer.py DB   (runs until killed). Or: hub_writer.py DB --check-sync
"""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "modules", "hub"))
import store as S


class Clock:
    def now(self):
        return 1000


db = sys.argv[1]
st = S.Store(db, Clock())
if len(sys.argv) > 2 and sys.argv[2] == "--check-sync":
    v = st.w.execute("PRAGMA synchronous").fetchone()[0]
    print("synchronous=%d" % v)
    sys.exit(0 if v == 2 else 1)  # 2 = FULL
n = 0
while True:
    n += 1
    _, eid = st.write("journal.test", "w", lambda c: (None, {"n": n}))
    sys.stdout.write("%d\n" % eid)
    sys.stdout.flush()
