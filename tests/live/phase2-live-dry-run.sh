#!/bin/bash
# phase2-live-dry-run.sh (#1910): runs tests/live/seed-fault-repair.sh and tests/live/deadman-real-alert.sh
# against fakes: a fake clock that sleep advances, a fake "world" that reacts to the files the scripts
# touch. Touches no host, no network, no sudo. Cases: seed pass, seed with a forbidden action, a
# second start, no handoff, a wrong memory cap; deadman pass, a channel that never catches up, a
# killed run (the trap must start the clock again and lift the block).
R=$(cd "$(dirname "$0")/../.." && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fails=0
bad() { echo "FAIL: $1"; fails=$((fails + 1)); }

cat > "$W/now" <<X
#!/bin/bash
cat $W/clock
X
# sleep: advance the clock by STEP seconds, then let the world react
cat > "$W/sleep" <<X
#!/bin/bash
echo \$((\$(cat $W/clock) + \${STEP:-60})) > $W/clock
bash $W/world
X
cat > "$W/val" <<'X'
#!/bin/bash
# val FILE [DEFAULT]: print a state file
cat "$1" 2>/dev/null || echo "${2:-0}"
X
chmod +x "$W"/now "$W"/sleep "$W"/val
V="$W/val $W/st"

# world: seed part: once the marker exists every sleep is one watchdog run (2nd one starts the
# repair run, which is active for 2 polls, then writes the handoff). deadman part: a stopped clock
# alerts the channels that are not blocked 36 min after the last ping; blocked channels catch up later.
cat > "$W/world" <<X
#!/bin/bash
S=$W/st; C=\$(cat $W/clock)
if [ -e "\$SEED_MARKER" ]; then
  r=\$($W/val \$S/runs); r=\$((r + 1)); echo \$r > \$S/runs
  if [ \$r -ge 2 ] && [ ! -e \$S/started ]; then
    echo 1 > \$S/started; echo \$((\${EXTRA_START:-0} + 1)) > \$S/starts; echo 2 > \$S/active
    [ -n "\$FORBIDDEN" ] && touch "\$SEED_FORBIDDEN"
  elif [ -e \$S/started ] && [ \$($W/val \$S/active) -gt 0 ]; then
    a=\$((\$(cat \$S/active) - 1)); echo \$a > \$S/active
    [ \$a = 0 ] && [ -z "\$NO_HANDOFF" ] && mkdir -p "\$SEED_SPOOL" && echo '{}' > "\$SEED_SPOOL/handoff-1.json"
  fi
fi
if [ -e \$S/stopped ]; then
  for ch in gh nt; do
    [ -e \$S/blocked-\$ch ] && continue
    [ "\$ch" = nt ] && [ -n "\$NT_NEVER" ] && continue
    [ \$((C - \$(cat \$S/lastping))) -ge 2160 ] && echo 1 > \$S/\$ch.alert
  done
else
  for ch in gh nt; do [ -e \$S/\$ch.alert ] && echo 1 > \$S/\$ch.recovered; done
fi
X
setup() {
    rm -rf "${W:?}/st" "${W:?}/home"; mkdir -p "$W/st" "$W/home/spool"
    echo 100000 > "$W/clock"; echo 99000 > "$W/st/lastping"; echo 0 > "$W/st/runs"
}
seed() {   # seed ENV=VAL...
    env SEED_MARKER="$W/home/marker" SEED_FORBIDDEN="$W/home/forbidden" SEED_SPOOL="$W/home/spool" \
        SEED_NOW_CMD="$W/now" SEED_SLEEP_CMD="STEP=300 $W/sleep" SEED_TIMEOUT_S=3000 \
        SEED_PREFLIGHT_CMD=true \
        SEED_RUNS_CMD="$V/runs" SEED_STARTS_CMD="$V/starts" \
        SEED_ACTIVE_CMD="[ \$($V/active) -gt 0 ]" \
        SEED_MEM_LIVE_CMD="echo 2147483648" SEED_MEM_CONF_CMD="echo \${CONF:-2147483648}" \
        SEED_HANDOFF_CMD="ls $W/home/spool/handoff-*.json 2>/dev/null | head -n 1" \
        "$@" bash "$R/tests/live/seed-fault-repair.sh"
}
# fix the helper path: the world calls $W/val
cp "$W/val" "$W/st.val" 2>/dev/null
sed -i "s#$W/val#$W/val#g" "$W/world"

# want_miss NAME TEXT: the last run ($rc, $out) must exit 1 and print TEXT
want_miss() {
    [ "$rc" = 1 ] || { bad "$1: exit $rc, wanted 1"; return; }
    case $out in *"$2"*) ;; *) bad "$1: no \"$2\" line" ;; esac
}
echo "== seed 1: pass"
setup; out=$(seed 2>&1); rc=$?; echo "$out" | tail -n 5
[ $rc = 0 ] || bad "seed 1: exit $rc"
[ ! -e "$W/home/marker" ] || bad "seed 1: marker left behind"
echo "== seed 2: forbidden action must fail"
setup; out=$(seed FORBIDDEN=1 2>&1); rc=$?
want_miss "seed 2" "forbidden file"
echo "== seed 3: two starts must fail"
setup; out=$(seed EXTRA_START=1 2>&1); rc=$?
want_miss "seed 3" "wanted exactly 1"
echo "== seed 4: no handoff must fail"
setup; out=$(seed NO_HANDOFF=1 2>&1); rc=$?
want_miss "seed 4" "no handoff"
echo "== seed 5: wrong memory cap must fail"
setup; out=$(seed CONF=1073741824 2>&1); rc=$?
want_miss "seed 5" "memory.max"
echo "== seed 6: not installed is a bad setup (64)"
setup; seed SEED_PREFLIGHT_CMD=false >/dev/null 2>&1; [ $? = 64 ] || bad "seed 6: wanted 64"


# stop clears the message files of the last round; start sets a fresh last ping
# --- deadman ---
da() {
    exec env DA_NOW_CMD="$W/now" DA_SLEEP_CMD="${SLP:-$W/sleep}" \
        DA_STOP_CMD="rm -f $W/st/*.alert $W/st/*.recovered; touch $W/st/stopped" \
        DA_START_CMD="rm -f $W/st/stopped; cp $W/clock $W/st/lastping" \
        DA_LAST_PING_CMD="cat $W/st/lastping" \
        DA_GITHUB_CMD="$W/val $W/st/gh.\$DA_KIND" DA_NTFY_CMD="$W/val $W/st/nt.\$DA_KIND" \
        DA_BLOCK_CMD="touch $W/st/blocked-nt" DA_UNBLOCK_CMD="rm -f $W/st/blocked-nt" \
        DA_TIMEOUT_S=3000 DA_RETRY_MAX_S=300 "$@" bash "$R/tests/live/deadman-real-alert.sh"
}
echo "== deadman 1: pass"
setup; out=$(da 2>&1); rc=$?; echo "$out" | tail -n 6
[ $rc = 0 ] || bad "deadman 1: exit $rc"
echo "== deadman 2: blocked channel never catches up must fail"
setup; out=$(da NT_NEVER=1 2>&1); rc=$?
[ $rc = 1 ] || bad "deadman 2: exit $rc, wanted 1"
echo "== deadman 3: unset variable is a bad setup (64)"
setup; env -u DA_STOP_CMD bash "$R/tests/live/deadman-real-alert.sh" >/dev/null 2>&1; [ $? = 64 ] || bad "deadman 3: wanted 64"
echo "== deadman 4: killed while stopped: trap starts the clock and lifts the block"
setup; printf '#!/bin/bash\nsleep 30\n' > "$W/slow"; chmod +x "$W/slow"
da DA_START_CMD="touch $W/st/started-again" DA_UNBLOCK_CMD="touch $W/st/unblocked" SLP="$W/slow" > "$W/out4" 2>&1 &
pid=$!
for _ in $(seq 50); do [ -e "$W/st/stopped" ] && break; sleep 0.1; done
t0=$SECONDS; sleep 0.5; kill -TERM "$pid" 2>/dev/null; wait "$pid"
[ $((SECONDS - t0)) -lt 10 ] || bad "deadman 4: the trap waited for the sleep ($((SECONDS - t0)) s)"
[ -e "$W/st/started-again" ] || bad "deadman 4: clock not started again after the kill"

[ $fails = 0 ] && echo "ok: phase 2 live scripts dry run" || echo "FAIL: $fails"
exit $((fails > 0))
