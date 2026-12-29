#!/bin/bash
# Tests for the master-log lines of check-disk-usage.py (#2908).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
cat > "$T/df" <<'EOF'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/x 100 50 50 $(cat "$PCT_FILE")% /"
EOF
printf '#!/bin/sh\nexit 0\n' > "$T/du"
printf '#!/bin/sh\nexit 0\n' > "$T/card"
printf '#!/bin/sh\nexit 0\n' > "$T/clean"
printf '#!/bin/sh\nexit 3\n' > "$T/bad"
chmod +x "$T"/*
mkdir "$T/log"
export PCT_FILE="$T/pct" DISK_DF="$T/df" DISK_DU="$T/du"
export DISK_CARD_CMD="$T/card" DISK_CLEAN_CMD="$T/clean"
export DISK_LOGDIR="$T/log" DISK_JOURNAL=true
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0
L="$T/ml/master.jsonl"
run() { # PCT STATEFILE [MASTER_LOG_CMD]
  echo "$1" > "$PCT_FILE"
  unset MASTER_LOG_CMD
  if [ -n "${3:-}" ]; then export MASTER_LOG_CMD="$3"; fi
  python3 -I "$D/check-disk-usage.py" --state "$T/$2.json" >/dev/null
}
run 50 a
chk "below warn: no line" '[ ! -s "$L" ]'
run 75 b
chk "warn: one disk line" '[ "$(grep -c resource.disk\" "$L")" = 1 ]'
run 95 c
chk "full: one disk_full line" '[ "$(grep -c resource.disk_full "$L")" = 1 ]'
chk "two lines total" '[ "$(wc -l < "$L")" = 2 ]'
run 76 b   # same level again: no repeat
chk "no repeat at same level" '[ "$(wc -l < "$L")" = 2 ]'
run 50 b   # below --rearm from level 1: cleared
chk "re-arm: one cleared line" '[ "$(grep -c resource.disk_cleared "$L")" = 1 ]'
chk "cleared line at level 1" 'grep resource.disk_cleared "$L" | grep -q "\"level\": *1"'
run 50 b   # repeat: old level is 0 now
chk "no repeat of cleared" '[ "$(grep -c resource.disk_cleared "$L")" = 1 ]'
run 50 e   # ok from level 0
chk "ok from level 0: no line" '[ "$(wc -l < "$L")" = 3 ]'
for m in "$T/missing" "$T/bad"; do
  run 95 "d$(basename "$m")" "$m"; rc=$?
  chk "exit 0 with $(basename "$m") master-log" '[ $rc = 0 ]'
done
exit $fail
