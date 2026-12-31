#!/bin/sh
# Tests for check-disk-usage.py and clean-claude-scratch.py (#720).
# Fake df (pct from a file), fake du, fake card command; a temp
# scratch tree. Never touches the board, /tmp/claude-UID or podman.
# shellcheck disable=SC2016,SC2034,SC2317  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# --- disk monitor -------------------------------------------------
cat > "$T/df" <<'EOF'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/x 100 50 50 $(cat "$PCT_FILE")% /"
EOF
cat > "$T/du" <<EOF
#!/bin/sh
printf '9999999\t/\n4194304\t%s/big\n2097152\t/home/someone/x\n1024\t/var\n' "$HOME"
EOF
cat > "$T/card" <<'EOF'
#!/bin/sh
[ -e "$CARD_FAIL" ] && { echo "boom" >&2; exit 1; }
printf '%s|' "$@" | tr '\n' ' ' >> "$CARD_LOG"; echo >> "$CARD_LOG"
EOF
mkdir "$T/log"; echo x > "$T/log/not-xz.log"
truncate -s 1536M "$T/log/a.log-1.xz"   # sparse: no real disk
truncate -s 1536M "$T/log/b.log-1.xz"
mkdir "$T/log/sub.xz"
export DISK_LOGDIR="$T/log"
mkdir "$T/noproc"; export PROC_ROOT="$T/noproc"  # real /proc may hold deleted files (#4074)
chmod +x "$T/df" "$T/du" "$T/card"
export PCT_FILE="$T/pct" CARD_LOG="$T/cards" CARD_FAIL="$T/fail"
export DISK_DF="$T/df" DISK_DU="$T/du" DISK_CARD_CMD="$T/card"
cat > "$T/clean" <<'EOF2'
#!/bin/sh
[ -e "$CLEAN_FAIL" ] && { echo "nope" >&2; exit 1; }
echo started >> "$CLEAN_LOG"
EOF2
chmod +x "$T/clean"
export DISK_CLEAN_CMD="$T/clean" CLEAN_LOG="$T/cleans" CLEAN_FAIL="$T/cfail"
# Fake journalctl (#1096): prints $JDIR/system or $JDIR/user (JSON
# lines) by scope; $JDIR/deny makes --system fail like a user not in
# group systemd-journal. Every call's args go to $JDIR/args.
export JDIR="$T/j" DISK_JOURNAL="$T/journalctl" TZ=UTC
mkdir "$JDIR"
cat > "$T/journalctl" <<'EOF3'
#!/bin/sh
echo "$*" >> "$JDIR/args"
case "$*" in
  *--system*) [ -e "$JDIR/deny" ] && { echo "No journal files were opened due to insufficient permissions." >&2; exit 1; }
              cat "$JDIR/system" 2>/dev/null ;;
  *) cat "$JDIR/user" 2>/dev/null ;;
esac
exit 0
EOF3
chmod +x "$T/journalctl"
: > "$CLEAN_LOG"
: > "$CARD_LOG"
run() {
  echo "$1" > "$PCT_FILE"
  python3 -I "$D/check-disk-usage.py" --warn 10 --urgent 40 \
    --critical 90 --rearm 5 --state "$T/state.json"
}
cards() { wc -l < "$CARD_LOG" | tr -d ' '; }

out=$(run 20)
check "card body gives xz total and budget" \
  'grep -q "Log archives (\*.xz): 3.0G (90-day budget about 2.9G)" "$CARD_LOG"'
check "10%: first run posts one card" '[ "$(cards)" = 1 ]'
check "journal line names the card" \
  'echo "$out" | grep -q "disk / 20% level 0->1 (card posted)"'
check "title vps1 disk at 20%, no P1" \
  'grep -q "^vps1 disk at 20%|" "$CARD_LOG" && ! grep -q P1 "$CARD_LOG"'
check "level-1 warn card has this-host and no P1 (#1217, #1198)" \
  'grep -q "^vps1 disk at 20%|.*|--label|this-host|$" "$CARD_LOG" && ! grep -q "P1" "$CARD_LOG"'
check "body masks own home as ~" 'grep -q "4.0G ~/big" "$CARD_LOG"'
check "body masks other homes" \
  'grep -q "/home/USER/x" "$CARD_LOG" && ! grep -q someone "$CARD_LOG"'
check "body skips the root line" '! grep -q "G /$" "$CARD_LOG"'
out=$(run 20)
check "second run: still one card" '[ "$(cards)" = 1 ]'
check "second run line says no card" 'echo "$out" | grep -q "1->1 (no card)"'
run 45 >/dev/null
check "40%: one urgent card with P1" \
  '[ "$(cards)" = 2 ] && tail -1 "$CARD_LOG" | grep -q "^Urgent: vps1 disk at 45%|.*|--label|P1|--label|this-host|$"'
run 30 >/dev/null; run 45 >/dev/null
check "back under urgent and up again: no new card" '[ "$(cards)" = 2 ]'
out=$(run 7)
check "under warn, above re-arm: level kept" \
  'echo "$out" | grep -q "level 2->2 (no card)"'
out=$(run 4)
check "below re-arm: re-armed" 'echo "$out" | grep -q "level 2->0 (re-armed)"'
run 20 >/dev/null
check "after re-arm: new card" '[ "$(cards)" = 3 ]'
run 95 >/dev/null
check "90%: critical card (skips urgent)" \
  '[ "$(cards)" = 4 ] && tail -1 "$CARD_LOG" | grep -q "^Critical: vps1 disk at 95%"'
run 4 >/dev/null; touch "$CARD_FAIL"
out=$(run 20)
check "failed post: level stays 0" \
  'echo "$out" | grep -q "level 0->0 (card failed (boom))"'
rm "$CARD_FAIL"; run 20 >/dev/null
check "next run retries the post" '[ "$(cards)" = 5 ]'
out=$(DISK_LOGDIR="$T/nope" run 20)
check "unreadable log dir: xz n/a" 'echo "$out" | grep -q "xz n/a$"'
python3 -I "$D/check-disk-usage.py" --warn 80 --urgent 70 \
  --state "$T/x.json" >/dev/null 2>&1
check "bad thresholds: exit 2" '[ $? = 2 ]'

# --- growth rate and time to full (#755) ---------------------------
cat > "$T/df2" <<'EOF2'
#!/bin/sh
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "/dev/x 100000000 $(cat "$USED_FILE") 50000000 $(cat "$PCT_FILE")% /"
EOF2
chmod +x "$T/df2"
export USED_FILE="$T/used"
# grow STATE_NAME: run at hourly steps; args: pct then used-KB list
gr() {  # gr PCT USED_KB HOURS_AGO
  echo "$1" > "$PCT_FILE"; echo "$2" > "$USED_FILE"
  DISK_DF="$T/df2" DISK_NOW=$((1000000 + $3 * 3600)) \
    python3 -I "$D/check-disk-usage.py" --warn 70 --urgent 80 \
    --critical 90 --rearm 65 --state "$T/g.json"
}
: > "$CARD_LOG"; rm -f "$T/g.json"
out=$(gr 50 1000000 0)
check "first sample: growth n/a" 'echo "$out" | grep -q "growth n/a, xz"'
out=$(gr 50 1000000 2)
check "steady: not growing, no card" \
  'echo "$out" | grep -q "not growing" && [ "$(cards)" = 0 ]'
out=$(gr 50 900000 3)
check "shrinking: no estimate, no card" \
  'echo "$out" | grep -q "not growing" && ! echo "$out" | grep -q "full in" && [ "$(cards)" = 0 ]'
rm -f "$T/g.json"; gr 66 1000000 0 >/dev/null
out=$(gr 67 7000000 2)
check "fast growth: rate and ETA in the line" \
  'echo "$out" | grep -q "growing 2930 MB/h, full in about 17 h"'
check "fast growth below 80%: urgent P1 card" \
  '[ "$(cards)" = 1 ] && grep -q "^Urgent: vps1 disk at 67%|.*Trend: growing 2930 MB/h, full in about 17 h.*|--label|P1|--label|this-host|$" "$CARD_LOG"'
out=$(gr 68 9000000 3)
check "still fast: no repeat card" \
  '[ "$(cards)" = 1 ] && echo "$out" | grep -q "level 2->2 (no card)"'
rm -f "$T/g.json"; : > "$CARD_LOG"; gr 66 1000000 0 >/dev/null
gr 66 1100000 2 >/dev/null
check "slow growth (ETA over 24 h): no card" '[ "$(cards)" = 0 ]'
rm -f "$T/g.json"; gr 40 1000000 0 >/dev/null
gr 40 9000000 2 >/dev/null
check "fast growth below re-arm: no card" '[ "$(cards)" = 0 ]'
rm -f "$T/g.json"
for h in 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28; do
  gr 50 1000000 "$h" >/dev/null
done
check "samples: 24 h window kept, bounded" \
  'python3 -I -c "import json,sys; n=len(json.load(open(sys.argv[1]))[\"samples\"]); sys.exit(not 20<=n<=26)" "$T/g.json"'
# old state file {level,pct}: migrates
echo '{"level": 1, "pct": 72}' > "$T/g.json"; : > "$CARD_LOG"
out=$(gr 72 1000000 0); rc=$?
check "old state file: reads, no crash, level kept" \
  '[ $rc = 0 ] && echo "$out" | grep -q "level 1->1 (no card) growth n/a" && grep -q samples "$T/g.json"'
echo '{"level": 1, "samples": [["x"], 5, [1,2,3], null]}' > "$T/g.json"
out=$(gr 72 1000000 0)
check "garbage samples: ignored" 'echo "$out" | grep -q "growth n/a"'

# --- cleanup start at critical (#1045) ----------------------------
cs() {
  echo "$1" > "$PCT_FILE"
  python3 -I "$D/check-disk-usage.py" --warn 10 --urgent 40 \
    --critical 90 --rearm 5 --state "$T/cs.json"
}
: > "$CLEAN_LOG"; cs 20 >/dev/null
check "below critical: no cleanup" '[ ! -s "$CLEAN_LOG" ]'
out=$(cs 95)
check "critical: cleanup started once" \
  '[ "$(wc -l < "$CLEAN_LOG" | tr -d " ")" = 1 ] && echo "$out" | grep -q "cleanup started$"'
cs 95 >/dev/null
check "critical again: not started twice" \
  '[ "$(wc -l < "$CLEAN_LOG" | tr -d " ")" = 1 ]'
cs 4 >/dev/null; cs 95 >/dev/null
check "after re-arm: started again" \
  '[ "$(wc -l < "$CLEAN_LOG" | tr -d " ")" = 2 ]'
cs 4 >/dev/null; touch "$CLEAN_FAIL"; : > "$CLEAN_LOG"
out=$(cs 95)
check "failed start: reported" 'echo "$out" | grep -q "cleanup failed (nope)$"'
rm "$CLEAN_FAIL"; cs 95 >/dev/null
check "failed start is retried" '[ "$(wc -l < "$CLEAN_LOG" | tr -d " ")" = 1 ]'

# --- jump vs trend (#1096) ----------------------------------------
# B = 14:00 UTC. qs STATE PCT: 25 samples, 15 min apart, used KB
# from the function u(i); prints the last run's line.
B=1000800
qs() {
  rm -f "$T/$1.json"; i=0
  while [ $i -le 24 ]; do
    echo "$2" > "$PCT_FILE"; u $i > "$USED_FILE"
    o=$(DISK_DF="$T/df2" DISK_NOW=$((B + i * 900)) \
      python3 -I "$D/check-disk-usage.py" --warn 70 --urgent 80 \
      --critical 90 --rearm 65 --state "$T/$1.json")
    i=$((i + 1))
  done
  echo "$o"
}
: > "$CARD_LOG"
# flat (+50 MB/h) with one +3.4 GB step between 17:45 and 18:00
u() { echo $((24000000 + $1 * 12800 + ($1 >= 16) * 3565158)); }
out=$(qs st1 50)
check "flat+step: jump reported apart from the trend" \
  'echo "$out" | grep -q "jumped +3.4 GB between 17:45 and 18:00; otherwise growing 48 MB/h, full in about 1019 h"'
# steady fast growth, 5 GB/h: every 15-min delta is 1.25 GB
u() { echo $((1000000 + $1 * 1310720)); }
out=$(qs st2 50)
check "steady 5 GB/h: a trend, not a jump" \
  'echo "$out" | grep -q "level 0->0 (ok) growing 5120 MB/h, full in about 10 h" && ! echo "$out" | grep -q jumped'
# cleanup drop of 3 GB on a flat disk
u() { echo $((24000000 - ($1 >= 10) * 3145728)); }
out=$(qs st3 50)
check "drop: reported as a jump, flat otherwise" \
  'echo "$out" | grep -q "jumped -3.0 GB between 16:15 and 16:30; otherwise not growing"'
# steady shrink
u() { echo $((24000000 - $1 * 50000)); }
out=$(qs st4 50)
check "steady shrink: not growing, no jump" \
  'echo "$out" | grep -q "level 0->0 (ok) not growing" && ! echo "$out" | grep -q jumped'
check "no cards from jump or trend runs" '[ "$(cards)" = 0 ]'

# --- disk was full between samples (#1096) --------------------------
jl() {  # jl SECONDS UNITFIELD UNIT MESSAGE: one journal JSON line
  printf '{"__REALTIME_TIMESTAMP":"%s000000","%s":"%s","MESSAGE":%s}\n' "$@"
}
# 16:00:24 UTC = 1008024; base for these runs: 16:15 = 1008900
{ jl 1008024 _SYSTEMD_UNIT b.service '"write: No space left on device"'
  jl 1008030 _SYSTEMD_UNIT a.service '"OSError: [Errno 28] x"'
  jl 1008058 _SYSTEMD_UNIT a.service '"ENOSPC while saving"'
  jl 1008059 _SYSTEMD_UNIT c.service '"all fine"'; } > "$JDIR/system"
fr() {  # fr NOW: one run at 30% (below every level)
  echo 30 > "$PCT_FILE"; echo 1000000 > "$USED_FILE"
  DISK_DF="$T/df2" DISK_NOW=$1 python3 -I "$D/check-disk-usage.py" \
    --warn 70 --urgent 80 --critical 90 --rearm 65 --state "$T/f.json"
}
: > "$CARD_LOG"; : > "$JDIR/args"
out=$(fr 1008900)
check "ENOSPC in journal at 30%: line says / was full" \
  'echo "$out" | grep -q "level 0->0 (ok) .*, / was full at 16:00 (3 errors, units: a.service, b.service) (card posted)$"'
check "was-full card: critical title, P1, units in body" \
  '[ "$(cards)" = 1 ] && grep -q "^Critical: / was full at 16:00|.*units: a.service, b.service.*|--label|P1|--label|this-host|$" "$CARD_LOG"'
check "first run scans the last 15 min, both journals" \
  'grep -q -- "--system .*--since=@1008000 --until=@1008900" "$JDIR/args" && grep -q -- "--user .*--since=@1008000" "$JDIR/args"'
: > "$JDIR/args"
out=$(fr 1009800)
check "next run scans from the last run" \
  'grep -q -- "--since=@1008900 --until=@1009800" "$JDIR/args"'
check "full again within 6 h: no second card" \
  '[ "$(cards)" = 1 ] && echo "$out" | grep -q "was full at 16:00 (3 errors.*(no card, one sent in the last 6 h)$"'
out=$(fr $((1008900 + 6 * 3600)))
check "after 6 h: a new card" '[ "$(cards)" = 2 ]'
# no ENOSPC: no card, no text
echo '{"__REALTIME_TIMESTAMP":"1008000000000","MESSAGE":"ok"}' > "$JDIR/system"
rm -f "$T/f.json"; : > "$CARD_LOG"
out=$(fr 1008900)
check "no ENOSPC: no card, no was-full text" \
  '[ "$(cards)" = 0 ] && ! echo "$out" | grep -q "was full"'
# system journal not readable: user journal still read
touch "$JDIR/deny"
{ jl 1008100 _SYSTEMD_USER_UNIT u.service '[69,78,79,83,80,67]'
  echo 'not json'; } > "$JDIR/user"
rm -f "$T/f.json"; : > "$CARD_LOG"
out=$(fr 1008900); rc=$?
check "system journal denied: user hit (byte-array msg) found, noted" \
  '[ $rc = 0 ] && echo "$out" | grep -q "/ was full at 16:01 (1 errors, units: u.service) (card posted), system journal not readable$"'
# failed post: window kept, next run scans it again and posts
rm -f "$T/f.json"; : > "$CARD_LOG"; touch "$CARD_FAIL"
out=$(fr 1008900)
check "was-full card failed: reported" 'echo "$out" | grep -q "(card failed (boom))"'
rm -f "$CARD_FAIL"; : > "$JDIR/args"
out=$(fr 1009800)
check "after a failed card: same window again, card posted" \
  'grep -q -- "--since=@1008000 " "$JDIR/args" && [ "$(cards)" = 1 ]'
rm -f "$JDIR/deny" "$JDIR/user" "$JDIR/system"

# --- scratch cleanup ----------------------------------------------
B="$T/base"; S="$T/sessions"; mkdir -p "$B/proj" "$B/other" "$S"
U1=11111111-1111-4111-8111-111111111111   # old: delete
U2=22222222-2222-4222-8222-222222222222   # new: keep
U3=33333333-3333-4333-8333-333333333333   # old dir, new file: keep
U4=44444444-4444-4444-8444-444444444444   # old, running: keep
U5=55555555-5555-4555-8555-555555555555   # old, dead session: delete
for u in $U1 $U2 $U3 $U4; do mkdir "$B/proj/$u"; echo x > "$B/proj/$u/f"; done
mkdir "$B/other/$U5" "$B/proj/not-a-uuid"; echo x > "$B/other/$U5/f"
mkdir -p "$T/target/$U1"; ln -s "$T/target" "$B/link"
ln -s "$T/target/$U1" "$B/proj/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
old="3 days ago"
for p in "$B/proj/$U1" "$B/proj/$U3" "$B/proj/$U4" "$B/other/$U5" \
    "$B/proj/not-a-uuid" "$T/target/$U1"; do
  touch -d "$old" "$p"
done
touch -d "$old" "$B/proj/$U1/f" "$B/proj/$U4/f" "$B/other/$U5/f"
printf '{"pid": %s, "sessionId": "%s"}\n' $$ $U4 > "$S/1.json"
printf '{"pid": 999999999, "sessionId": "%s"}\n' $U5 > "$S/2.json"
echo '{bad json' > "$S/3.json"
clean() {
  python3 -I "$D/clean-claude-scratch.py" --base "$B" --sessions "$S" "$@"
}
out=$(clean --dry-run)
want="would delete $B/other/$U5
would delete $B/proj/$U1"
check "dry-run lists only the old dirs" \
  '[ "$(echo "$out" | grep "^would delete /")" = "$want" ]'
check "dry-run deletes nothing" '[ -d "$B/proj/$U1" ] && [ -d "$B/other/$U5" ]'
check "dry-run summary" 'echo "$out" | tail -1 | grep -q "^scratch: 2 would delete"'
out=$(clean)
check "real run deletes the two old dirs" \
  '[ ! -e "$B/proj/$U1" ] && [ ! -e "$B/other/$U5" ]'
check "keeps new, new-file, running, non-uuid" \
  '[ -d "$B/proj/$U2" ] && [ -d "$B/proj/$U3" ] && [ -d "$B/proj/$U4" ] && [ -d "$B/proj/not-a-uuid" ]'
check "never follows symlinks" '[ -d "$T/target/$U1" ] && [ -d "$B/proj/aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa" ]'
check "real run summary" 'echo "$out" | tail -1 | grep -q "^scratch: 2 deleted"'
clean --days 0 >/dev/null 2>&1
check "--days under 1 refused" '[ $? != 0 ] && [ -d "$B/proj/$U2" ]'

# --- transcripts and pip cache (#1045) ------------------------------
P="$T/projects"; PC="$T/pipcache"; mkdir -p "$P/p1/s1/subagents" "$PC"
for f in a b open fresh new-gz; do
  seq 1 3000 | sed 's/.*/{"type":"x","n":&,"text":"hello world"}/' > "$P/p1/$f.jsonl"
done
cp "$P/p1/a.jsonl" "$P/p1/s1/subagents/agent-1.jsonl"
echo keep > "$P/p1/notes.txt"
echo old > "$P/p1/new-gz.jsonl.gz"
ln -s "$P/p1/a.jsonl" "$P/p1/link.jsonl"
ln -s "$T/target" "$P/dirlink"
touch -d "3 days ago" "$P/p1/a.jsonl" "$P/p1/b.jsonl" "$P/p1/open.jsonl" \
  "$P/p1/new-gz.jsonl" "$P/p1/s1/subagents/agent-1.jsonl" "$P/p1/notes.txt"
touch -h -d "3 days ago" "$P/p1/link.jsonl"
cp "$P/p1/a.jsonl" "$T/a.orig"; A_MT=$(stat -c %Y "$P/p1/a.jsonl")
cat > "$T/pip" <<'EOF2'
#!/bin/sh
echo "$@" >> "$PIP_LOG"; rm -rf "$PIP_CACHE_DIR"/*
EOF2
chmod +x "$T/pip"; export PIP_LOG="$T/piplog"; : > "$PIP_LOG"
head -c 2097152 /dev/zero > "$PC/wheel"
sh -c 'exec 9<"$1"; sleep 60' x "$P/p1/open.jsonl" &
HOLD=$!
tclean() {
  python3 -I "$D/clean-claude-scratch.py" --base "$B" --sessions "$S" \
    --projects "$P" --pip-cache "$PC" --pip-mb 1 --pip-cmd "$T/pip" "$@"
}
out=$(tclean --dry-run)
check "dry-run: transcripts counted, none changed" \
  'echo "$out" | grep -q "^transcripts: 3 would gzip" && [ -f "$P/p1/a.jsonl" ] && [ ! -e "$P/p1/a.jsonl.gz" ]'
check "dry-run: pip not purged" \
  'echo "$out" | grep -q "pip cache: 2 MB, would purge" && [ ! -s "$PIP_LOG" ]'
out=$(tclean)
check "old transcripts gzipped, originals gone" \
  '[ -f "$P/p1/a.jsonl.gz" ] && [ ! -e "$P/p1/a.jsonl" ] && [ -f "$P/p1/b.jsonl.gz" ] && [ -f "$P/p1/s1/subagents/agent-1.jsonl.gz" ]'
check "gzip content is identical, mtime kept" \
  '[ "$(gzip -dc "$P/p1/a.jsonl.gz" | md5sum)" = "$(md5sum < "$T/a.orig")" ] && [ "$(stat -c %Y "$P/p1/a.jsonl.gz")" = "$A_MT" ]'
check "fresh transcript untouched" '[ -f "$P/p1/fresh.jsonl" ] && [ ! -e "$P/p1/fresh.jsonl.gz" ]'
check "symlink untouched (not gzipped, not removed)" \
  '[ -L "$P/p1/link.jsonl" ] && [ ! -e "$P/p1/link.jsonl.gz" ]'
check "open file untouched" '[ -f "$P/p1/open.jsonl" ] && [ ! -e "$P/p1/open.jsonl.gz" ]'
check "existing .gz never overwritten" \
  '[ "$(cat "$P/p1/new-gz.jsonl.gz")" = old ] && [ -f "$P/p1/new-gz.jsonl" ]'
check "non-jsonl files untouched, no tmp left" \
  '[ -f "$P/p1/notes.txt" ] && [ -z "$(find "$P" -name "*.tmp")" ]'
check "transcript summary line" 'echo "$out" | grep -q "^transcripts: 3 gzipped, 0 MB -> 0 MB"'
check "pip cache purged when over limit" \
  'echo "$out" | grep -q "pip cache: 2 MB purged" && grep -q "^cache purge$" "$PIP_LOG"'
check "scratch summary still last" 'echo "$out" | tail -1 | grep -q "^scratch:"'
: > "$PIP_LOG"; out=$(tclean)
check "second run: nothing to gzip, pip small: kept" \
  'echo "$out" | grep -q "^transcripts: 0 gzipped" && echo "$out" | grep -q "pip cache: 0 MB, kept" && [ ! -s "$PIP_LOG" ]'
kill $HOLD 2>/dev/null

# Default cleanup (#2631): the scratch script, not the removed unit.
dflt=$(env -u DISK_CLEAN_CMD python3 -I -c 'import importlib.util as u,sys
s=u.spec_from_file_location("c",sys.argv[1]);m=u.module_from_spec(s)
s.loader.exec_module(m);print(" ".join(m.clean_cmd()))' "$D/check-disk-usage.py")
check "default cleanup runs clean-claude-scratch.py, no unit (#2631)" \
  'echo "$dflt" | grep -q "^/usr/bin/python3 -I .*/clean-claude-scratch.py$" && ! echo "$dflt" | grep -q "\.service"'
CB="$T/cbase"; CU=66666666-6666-4666-8666-666666666666
mkdir -p "$CB/p/$CU" "$T/cs2"; echo x > "$CB/p/$CU/f"
touch -d "3 days ago" "$CB/p/$CU/f" "$CB/p/$CU"
echo 95 > "$PCT_FILE"
out=$(env -u DISK_CLEAN_CMD DISK_CLEAN_ARGS="--base $CB --sessions $T/cs2 --projects $T/cs2 --pip-cache $T/cs2" \
  python3 -I "$D/check-disk-usage.py" --warn 10 --urgent 40 \
  --critical 90 --rearm 5 --state "$T/dflt.json")
check "critical, default cleanup: old scratch dir deleted (#2631)" \
  '[ ! -e "$CB/p/$CU" ] && echo "$out" | grep -q "cleanup started$"'

# Retired units (#2618): cleanups.timer runs these jobs; their old
# unit files must stay deleted (snapshot-disk-fill too, #3326).
check "retired check/scratch/podman unit files are gone (#2618)" \
  '(for n in check-disk-usage clean-claude-scratch prune-podman-images snapshot-disk-fill; do for x in timer service; do [ ! -e "$D/$n.$x" ] || exit 1; done; done)'
check "snapshot-disk-fill unit files and worker installer are gone (#3326)" \
  '[ ! -e "$D/snapshot-disk-fill.timer" ] && [ ! -e "$D/snapshot-disk-fill.service" ] && [ ! -e "$D/install-worker-snapshot-timers.sh" ]'

[ $fail = 0 ] && echo "all disk-monitor tests passed"
exit $fail
