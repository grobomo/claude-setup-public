#!/bin/bash
# Tests for the master-log lines of check-heartbeat.py (#2921).
# Fake gh serves one heartbeat issue; no network.
set -u
# shellcheck disable=SC2034  # used in eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
cat > "$T/gh" <<'G'
#!/usr/bin/env python3
import json, os, sys
p = sys.argv[2]
if "labels=heartbeat" in p:
    print(json.dumps([{"number": 1, "author_association": "OWNER",
        "body": "last-seen-epoch: 1000000\n"}]))
elif "labels=server-down" in p:
    f = os.environ["ALERTS"]
    print(open(f).read() if os.path.exists(f) else "[]")
elif "labels=" in p:
    print("[]")
else:
    print("{\"number\": 9}")
G
chmod +x "$T/gh"
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"
export GH="$T/gh" REPO=o/r ALERTS="$T/alerts"
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0
L="$T/ml/master.jsonl"
run() { python3 -I "$D/check-heartbeat.py" >/dev/null 2>&1; }
NOW=$((1000000+7200)) run; rc_stale=$?
chk "stale: one heartbeat.missing line, level 2" '[ "$(grep -c "heartbeat.missing" "$L")" = 1 ] && grep -q "\"level\": *2" "$L"'
rm -rf "$T/ml"
NOW=$((1000000+60)) run
chk "fresh, no alert: no line" '[ ! -s "$L" ]'
echo '[{"number":5,"body":"x"}]' > "$T/alerts"
NOW=$((1000000+60)) run
chk "recovery: one level 1 line" '[ "$(wc -l < "$L")" = 1 ] && grep -q "\"level\": *1" "$L"'
rm -f "$T/alerts"
for m in "$T/missing" "$T/bad"; do
  NOW=$((1000000+7200)) MASTER_LOG_CMD="$m" run; rc=$?
  chk "exit unchanged with $(basename "$m") master-log" '[ $rc = $rc_stale ]'
done
exit $fail
