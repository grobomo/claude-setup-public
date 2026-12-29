#!/bin/bash
# Offline test for #3938: open_reminders() holds a card only for a
# reminder in the board repo, not a same-numbered issue elsewhere.
# S=path overrides the router (mutations).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/route-cards-to-workers"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
printf 'REPO=owner/board\n' >"$T/board.env"
python3 -I - "$T/s.db" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE items(id INTEGER PRIMARY KEY, kind TEXT, repo TEXT, issue INTEGER, status TEXT)")
c.executemany("INSERT INTO items(kind,repo,issue,status) VALUES('reminder',?,?,'waiting')",
              [("owner/board", 11), ("owner/other", 12), (None, 13)])
c.commit()
PY
OUT=$(BOARD_CONFIG=$T/board.env ROUTE_SECRETARY_DB=$T/s.db python3 -I - "$S" <<'PY'
import sys, importlib.machinery, importlib.util
l = importlib.machinery.SourceFileLoader("r", sys.argv[1])
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("r", l)); l.exec_module(m)
print(sorted(m.open_reminders()))
PY
)
echo "got $OUT"
if [ "$OUT" = "[11, 13]" ]; then echo "PASS same repo (and old NULL row) holds, other repo does not"; else echo "FAIL expected [11, 13]"; exit 1; fi
