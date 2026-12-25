#!/bin/bash
# Tests for the master-log lines of check-disk-usage.py (#2908).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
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
  [ -n "${3:-}" ] && export MASTER_LOG_CMD="$3" || unset MASTER_LOG_CMD
  python3 -I "$D/check-disk-usage.py" --state "$T/$2.json" >/dev/null
}
run 50 a
[ ! -s "$L" ] && ok "below warn: no line" || bad "below warn: no line"
run 75 b
[ "$(grep -c resource.disk\" "$L")" = 1 ] && ok "warn: one disk line" || bad "warn: one disk line"
run 95 c
[ "$(grep -c resource.disk_full "$L")" = 1 ] && ok "full: one disk_full line" || bad "full: one disk_full line"
[ "$(wc -l < "$L")" = 2 ] && ok "two lines total" || bad "two lines total"
run 76 b   # same level again: no repeat
[ "$(wc -l < "$L")" = 2 ] && ok "no repeat at same level" || bad "no repeat at same level"
for m in "$T/missing" "$T/bad"; do
  run 95 "d$(basename "$m")" "$m"; rc=$?
  [ $rc = 0 ] && ok "exit 0 with $(basename "$m") master-log" || bad "exit with $(basename "$m")"
done
exit $fail
