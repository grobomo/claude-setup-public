#!/bin/bash
# kill -9 the writer 20 times at random points (seeded), restart, check
# integrity_check = ok, event ids contiguous, every acked write present (#1767).
# Process kill keeps OS-cached writes, so also check synchronous=FULL by name.
set -u
H=$(cd "$(dirname "$0")" && pwd)
R=${ROUNDS:-20}
T=$(mktemp -d /tmp/hub-crash-XXXXXX)
trap 'rm -rf "$T"' EXIT
DB=$T/hub.db
RANDOM=${SEED:-1767}
fail() { echo "FAIL: $*"; exit 1; }
python3 -I "$H/hub_writer.py" "$DB" --check-sync \
  || fail "synchronous is not FULL"
for i in $(seq 1 "$R"); do
  python3 -I "$H/hub_writer.py" "$DB" >> "$T/acks" &
  P=$!
  sleep "0.$((RANDOM % 9 + 1))"
  kill -9 "$P"
  wait "$P" 2>/dev/null
  python3 -I - "$DB" "$T/acks" <<'PY' || fail "round $i"
import sqlite3, sys
db, acks = sys.argv[1:]
c = sqlite3.connect(db)
r = c.execute("PRAGMA integrity_check").fetchone()[0]
assert r == "ok", "integrity_check: " + r
ids = [x[0] for x in c.execute("SELECT id FROM event ORDER BY id")]
assert ids == list(range(1, len(ids) + 1)), "event ids not contiguous"
acked = [int(l) for l in open(acks) if l.strip().isdigit()]
assert not acked or max(acked) <= len(ids), "acked write lost: %d > %d" % (max(acked), len(ids))
print("last=%d acked=%d" % (len(ids), len(acked)))
PY
done
echo "PASS: $R kill -9 rounds"
