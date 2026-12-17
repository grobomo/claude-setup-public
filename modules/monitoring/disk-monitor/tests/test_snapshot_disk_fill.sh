#!/bin/sh
# Tests for snapshot-disk-fill.py (#1198): fake df and du, a temp dir.
# shellcheck disable=SC2034,SC2317  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
cat > "$T/df" <<'E'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/x 100 50 50 $(cat "$PCT_FILE")% /"
E
cat > "$T/du" <<'E'
#!/bin/sh
printf '5242880\t%s/big\n1024\t%s/small\n' "$1" "$1"
E
chmod +x "$T/df" "$T/du"
export PCT_FILE="$T/pct" DISK_DF="$T/df" DISK_DU="$T/du" TZ=UTC
export SNAP_ROOTS="/r1:/r2"
S="$D/snapshot-disk-fill.py"
SD="$T/snaps"
run() { python3 -I "$S" --dir "$SD" "$@"; }
n() { find "$SD" -name 'snapshot-*.txt' 2>/dev/null | wc -l; }
# an open 3 MB file held by this shell, found via fake /proc
mkdir -p "$T/proc/42/fd"; echo c > "$T/proc/42/comm"
head -c 3145728 /dev/zero > "$T/held"; ln -s "$T/held" "$T/proc/42/fd/3"
export SNAP_PROC="$T/proc"

echo 89 > "$PCT_FILE"; export DISK_NOW=1000000
out=$(run)
check "89%: no snapshot" '[ "$(n)" = 0 ] && echo "$out" | grep -q "no snapshot"'
echo 90 > "$PCT_FILE"
out=$(run)
check "90%: one snapshot" '[ "$(n)" = 1 ]'
f=$(ls "$SD"/snapshot-*.txt)
check "has du rows, biggest first, per root" \
  'grep -q "5120 MB  /r1/big" "$f" && grep -q "under /r2" "$f"'
check "has open file row (3 MB, pid 42)" 'grep -q "3 MB  pid 42 .*held" "$f"'
export DISK_NOW=1000300
run >/dev/null
check "5 min later: rate limited" '[ "$(n)" = 1 ]'
export DISK_NOW=1000601
run >/dev/null
check "10 min later: second snapshot" '[ "$(n)" = 2 ]'
echo 50 > "$PCT_FILE"; export DISK_NOW=1002000
run >/dev/null
check "back to 50%: no new snapshot" '[ "$(n)" = 2 ]'
echo 95 > "$PCT_FILE"
i=0; while [ $i -lt 25 ]; do
  DISK_NOW=$((1010000 + i * 700)); export DISK_NOW; run >/dev/null; i=$((i+1))
done
check "keeps only 20" '[ "$(n)" = 20 ]'
check "no .tmp left" '[ -z "$(find "$SD" -name '*.tmp')" ]'

# card links newest snapshot (check-disk-usage.py)
export DISK_SNAP_DIR="$SD"
check "check-disk-usage names newest snapshot" \
  "python3 -I -c \"import importlib.util as u;s=u.spec_from_file_location('c','$D/check-disk-usage.py');m=u.module_from_spec(s);s.loader.exec_module(m);print(m.newest_snapshot())\" | grep -q 'snapshot-.*txt'"
check "none when dir empty" \
  "DISK_SNAP_DIR=$T/none python3 -I -c \"import importlib.util as u;s=u.spec_from_file_location('c','$D/check-disk-usage.py');m=u.module_from_spec(s);s.loader.exec_module(m);print(m.newest_snapshot())\" | grep -q None"
[ $fail = 0 ] && echo "all snapshot tests passed"
exit $fail
