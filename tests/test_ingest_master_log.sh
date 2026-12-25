#!/bin/bash
# ingest + verify -> master-log (#2979, part of #1728).
# MASTER_LOG_CMD=path overrides the writer (the bad-writer case).
# shellcheck disable=SC2016,SC2034,SC1010  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
J=$MASTER_LOG_DIR/master.jsonl
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
py() { python3 -I - "$D" <<'PY'
import sys, os
d = sys.argv[1]
sys.path.insert(0, d + "/modules/ingest")
import ingest, verify
case = os.environ["CASE"]
z = {"items": 0, "deadlines": 0, "pain": 0, "errors": []}
if case == "quiet":
    ingest._log_run(z)
elif case == "done":
    ingest._log_run(dict(z, items=2, deadlines=1))
elif case == "failed":
    ingest._log_run(dict(z, items=1, errors=["POST /tasks: HTTP 500", "x"]))
elif case == "hub":
    def boom(*a, **k): raise ingest.HubError("socket gone")
    ingest.run = boom
    print("rc", ingest.main(["--socket", "s", "--queue-copy", "q"]))
elif case == "mismatch":
    card = {"number": 7, "state": "open", "title": "a", "column": "x"}
    verify.hub_view = lambda s: {}
    verify.FIELDS = ("title",)
    print("n", len(verify.verify("s", "r", reader=lambda r: [card], log=lambda m: None)))
PY
}
CASE=quiet py
chk "Q quiet run writes no line" '[ ! -s "$J" ]'
CASE="done" py
chk "D one done line, level 1" '[ "$(grep -c ingest.done "$J")" = 1 ] && grep ingest.done "$J" | grep -q "\"level\": *1" && grep ingest.done "$J" | grep -q "\"ingest\""'
chk "D counts in text" 'grep -q "items=2 deadlines=1" "$J"'
CASE=failed py
chk "F failed line, level 2" 'grep ingest.failed "$J" | grep -q "\"level\": *2"'
rm -rf "$MASTER_LOG_DIR"; CASE=hub py >"$T/o"
chk "H hub error: failed line" '[ "$(grep -c "socket gone" "$J")" = 1 ] && grep -q "rc 1" "$T/o"'
CASE=mismatch py >"$T/o"
chk "M mismatch line, level 2, subject #7" 'grep ingest.verify_mismatch "$J" | grep -q "\"level\": *2" && grep ingest.verify_mismatch "$J" | grep -q "#7" && grep -q "n 1" "$T/o"'
printf '#!/bin/sh\nexit 3\n' >"$T/bad"; chmod +x "$T/bad"
for w in /nonexistent "$T/bad"; do
  MASTER_LOG_CMD=$w CASE=mismatch py >"$T/o" 2>&1
  chk "W writer $w: verify still works" 'grep -q "n 1" "$T/o"'
  MASTER_LOG_CMD=$w CASE=hub py >"$T/o" 2>&1
  chk "W writer $w: ingest still works" 'grep -q "rc 1" "$T/o"'
done
exit $fail
