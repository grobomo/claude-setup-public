#!/bin/bash
# Closed card at critical re-posts once (#4086, part of #3765).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
cat > "$T/df" <<'X'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/x 100 50 50 $(cat "$PCT_FILE")% /"
X
printf '#!/bin/sh\nexit 0\n' > "$T/du"
printf '#!/bin/sh\nexit 0\n' > "$T/clean"
cat > "$T/card" <<'X'
#!/bin/sh
echo x >> "$CARDS"; echo "Queued: #$(wc -l < "$CARDS")00 $1"
X
# fake gh side of board is-open: $OPEN_RC is its exit code
printf '#!/bin/sh\nexit "$(cat "$OPEN_RC")"\n' > "$T/isopen"
chmod +x "$T"/*
export PCT_FILE="$T/pct" OPEN_RC="$T/rc" CARDS="$T/cards"
export DISK_DF="$T/df" DISK_DU="$T/du" DISK_CARD_CMD="$T/card"
export DISK_CLEAN_CMD="$T/clean" DISK_OPEN_CMD="$T/isopen"
export DISK_LOGDIR="$T/log" DISK_JOURNAL=true DISK_SNAP_DIR=""
export MASTER_LOG_CMD=true PROC_ROOT="$T/proc"
mkdir "$T/log"; : > "$CARDS"
run() { echo "$1" > "$PCT_FILE"; echo "$2" > "$OPEN_RC"
  python3 -I "$D/check-disk-usage.py" --state "$T/s.json" >/dev/null; }
n() { wc -l < "$CARDS" | tr -d ' '; }
run 91 0;  chk "first run at 91%: one card" '[ "$(n)" = 1 ]'
run 92 0;  chk "card open: no new card" '[ "$(n)" = 1 ]'
run 92 3;  chk "gh failed: no new card" '[ "$(n)" = 1 ]'
run 92 1;  chk "card closed, still critical: one new card" '[ "$(n)" = 2 ]'
run 92 0;  chk "new card open: none more" '[ "$(n)" = 2 ]'
chk "state keeps the new card number" 'grep -q "\"card\": 200" "$T/s.json"'
run 85 1;  chk "below critical, closed: no card" '[ "$(n)" = 2 ]'
run 60 1;  chk "below 65%: re-armed" 'grep -q "\"level\": 0" "$T/s.json"'
run 91 0;  chk "re-armed, critical again: one card" '[ "$(n)" = 3 ]'
# older state file: level 3, no card key
echo '{"level": 3, "pct": 91, "samples": []}' > "$T/s.json"
run 91 0;  chk "old state, no card number: one card" '[ "$(n)" = 4 ]'
run 91 0;  chk "then recorded: no repeat" '[ "$(n)" = 4 ]'
exit $fail
