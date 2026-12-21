#!/bin/bash
# Backup while a writer runs, restore to a fresh path, check the copy (#1767).
set -u
H=$(cd "$(dirname "$0")" && pwd)
export HUBDIR=$H/../../modules/hub
B=$H/../../modules/hub/backup.py
T=$(mktemp -d /tmp/hub-backup-XXXXXX)
trap 'kill $W 2>/dev/null; rm -rf "$T"' EXIT
fail() { echo "FAIL: $*"; exit 1; }
python3 -I "$H/hub_writer.py" "$T/hub.db" > "$T/acks" &
W=$!
for i in $(seq 1 100); do
  [ "$(wc -l < "$T/acks")" -ge 300 ] && break
  sleep 0.1
done
ACKED=$(tail -n 1 "$T/acks")
[ -n "$ACKED" ] || fail "writer produced nothing"
python3 -I "$B" backup "$T/hub.db" "$T/b.db" || fail "backup"
sleep 0.3
kill -9 $W; wait $W 2>/dev/null
[ ! -e "$T/b.db-wal" ] || fail "backup has a wal file"
python3 -I "$B" restore "$T/b.db" "$T/r.db" || fail "restore"
python3 -I "$B" restore "$T/b.db" "$T/r.db" 2>/dev/null && fail "overwrote existing db"
python3 -I - "$T/r.db" "$ACKED" <<'PY' || fail "restored copy"
import os, sqlite3, sys
db, acked = sys.argv[1], int(sys.argv[2])
sys.path.insert(0, os.environ["HUBDIR"])
import store as S
c = sqlite3.connect(db)
assert c.execute("PRAGMA integrity_check").fetchone()[0] == "ok", "integrity"
last = c.execute("SELECT MAX(id) FROM event").fetchone()[0]
assert last >= acked, "last %s < acked-before-backup %s" % (last, acked)
n = c.execute("SELECT COUNT(*) FROM event").fetchone()[0]
assert n == last, "ids not contiguous"
c.close()
s = S.Store(db, type("C", (), {"now": lambda s: 1})())  # opens and migrates the copy
assert s.integrity_ok() and s.events_after(last - 1)[-1]["id"] == last
print("restored last=%d acked_before=%d" % (last, acked))
PY
echo "PASS: backup under load, restore, read"
