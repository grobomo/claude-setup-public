#!/bin/sh
# Tests for snapshot-disk-fill.py (#1198): fake df and du, a temp dir.
# shellcheck disable=SC2016,SC2034,SC2317  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
cat > "$T/df" <<'E'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/x 100 20480 50 $(cat "$PCT_FILE")% /"
E
cat > "$T/du" <<'E'
#!/bin/sh
[ "$1" = /h ] && printf '7340032\t/h/clone\n9999999\t/h/.cache\n8888888\t/h/.cache/pip\n' && exit 0
printf '5242880\t%s/big\n1024\t%s/small\n' "$1" "$1"
E
chmod +x "$T/df" "$T/du"
cat > "$T/dutot" <<'E2'
#!/bin/sh
printf '10240\t%s\n' "$2"
E2
chmod +x "$T/dutot"
export DISK_DU_TOTAL="$T/dutot -xsk"
export PCT_FILE="$T/pct" DISK_DF="$T/df" DISK_DU="$T/du" TZ=UTC
export SNAP_ROOTS="/r1:/r2" SNAP_HOME=/h
S="$D/snapshot-disk-fill.py"
SD="$T/snaps"
run() { python3 -I "$S" --dir "$SD"; }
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
check "own home section lists big dir" \
  'grep -q "7168 MB  /h/clone" "$f"'
check "home section skips .cache" \
  '! grep -q "/h/.cache" "$f"'
check "unaccounted = used 20 MB - du 10 MB" \
  'grep -qx "unaccounted: 10 MB" "$f"'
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
# two fake worker accounts: one snapshot each in the card
for w in w1 w2; do
  mkdir -p "$T/home/$w/.local/state/claude-setup/disk-snapshots"
  echo x > "$T/home/$w/.local/state/claude-setup/disk-snapshots/snapshot-2.txt"
done
export DISK_SNAP_DIR="$T/home/w1/.local/state/claude-setup/disk-snapshots:$T/home/w2/.local/state/claude-setup/disk-snapshots"
cat > "$T/card" <<'E2'
#!/bin/sh
printf '%s\n' "$2" > "$CARD_OUT"
E2
chmod +x "$T/card"
export CARD_OUT="$T/card.out" DISK_CARD_CMD="$T/card"
python3 -I -c "import importlib.util as u;s=u.spec_from_file_location('c','$D/check-disk-usage.py');m=u.module_from_spec(s);s.loader.exec_module(m);print(m.post_full_card('/ was full at 01:00 (1 errors, units: a)',type('A',(),{'path':'/'})(),'t'))" >/dev/null
check "card names a snapshot per account" \
  '[ "$(grep -c "snapshot-2.txt" "$CARD_OUT")" = 2 ]'
check "card mentions unaccounted line" 'grep -q unaccounted "$CARD_OUT"'
# installer: fake as-worker records its calls
cat > "$T/asw" <<'E2'
#!/bin/sh
cat > /dev/null
echo "$1" >> "$ASW_LOG"
[ "$1" = bad ] && exit 1
exit 0
E2
chmod +x "$T/asw"
export ASW_LOG="$T/asw.log" AS_WORKER="$T/asw"
IN="$D/install-worker-snapshot-timers.sh"
out=$("$IN" w1 bad w2); rc=$?
check "installer: one call per account" '[ "$(wc -l < "$ASW_LOG")" = 3 ]'
check "installer: failure reported, others done, exit 1" \
  '[ $rc = 1 ] && echo "$out" | grep -q "FAIL bad" && echo "$out" | grep -q "ok   w2"'
check "installer --dry-run calls nothing" \
  '[ "$("$IN" --dry-run w1 | wc -l)" = 1 ] && [ "$(wc -l < "$ASW_LOG")" = 3 ]'
[ $fail = 0 ] && echo "all snapshot tests passed"
exit $fail
