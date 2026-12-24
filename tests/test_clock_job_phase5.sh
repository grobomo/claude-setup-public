#!/bin/bash
# Test (#2641, part of #1728): the five phase 5 ticks run as
# fast-lane clock jobs. Switch not shadow: no transient unit, no
# write. Shadow: one systemd-run with RuntimeMaxSec=OLD (never
# TimeoutStartSec), sg claude-hub. Old units are gone.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs-fast.d
C=$R/modules/claude/continuous-work/retired-units.d
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
ls "$R"/modules/phase5/units/*.timer "$R"/modules/phase5/units/*.service \
  >/dev/null 2>&1 && no "old units still there" || ok "old units deleted"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/home" "$T/st/cutover"
# stubs: systemd-run logs args, then runs its command; sg runs -c
cat >"$T/sdr" <<'S'
#!/bin/bash
echo "$@" >>"$STUB_ARGS"
while [ "${1#-}" != "$1" ]; do case $1 in -p|-E) shift;; esac; shift; done
exec "$@"
S
printf '#!/bin/bash\n[ "$1" = claude-hub ] && [ "$2" = -c ] && echo "$3" >>"$STUB_CMDS"\n' >"$T/sg"
printf '#!/bin/bash\nexit "${STUB_ACTIVE:-3}"\n' >"$T/sc"
chmod +x "$T/sdr" "$T/sg" "$T/sc"
run() { HOME=$T/home STATE=$T/st STUB_ARGS=$T/args STUB_CMDS=$T/cmds \
  SYSTEMD_RUN=$T/sdr SYSTEMCTL=$T/sc SG=$T/sg "$J/phase5-$1" >/dev/null 2>&1; }
# name pair max every
while read -r n p max ev; do
  f=$J/phase5-$n
  [ -x "$f" ] && bash -n "$f" && ok "$n executable" || no "$n missing"
  sed -n 2p "$f" | grep -q '^# Clock user job (#' && ok "$n header" || no "$n header"
  python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); assert m=={"every":int(sys.argv[2]),"timeout":10}, m' \
    "$f.json" "$ev" && ok "$n manifest every $ev" || no "$n manifest"
  grep -qx "phase5-$n clock 1728" "$C/phase5-$n" && ok "$n retired" || no "$n not retired"
  rm -f "$T/args" "$T/cmds" "$T/st"/cutover/*
  if [ "$p" != - ]; then
    echo old >"$T/st/cutover/$p"; run "$n"; rc=$?
    [ $rc = 0 ] && [ ! -e "$T/args" ] && [ ! -e "$T/cmds" ] \
      && [ -z "$(ls -A "$T/home")" ] && ok "$n: switch $p old, no write" \
      || no "$n: switch old but it ran (rc $rc)"
    echo shadow >"$T/st/cutover/$p"
  fi
  run "$n"; rc=$?
  a=$(cat "$T/args" 2>/dev/null)
  [ $rc = 0 ] && case $a in *"--unit=clock-$n-run"*"RuntimeMaxSec=$max "*) true;; *) false;; esac \
    && ! grep -q TimeoutStartSec "$T/args" && grep -q -- --no-block "$T/args" \
    && ok "$n: transient unit, RuntimeMaxSec=$max" || no "$n: systemd-run args: $a"
  grep -q "^exec .*$(echo "$n" | sed 's/-tick$/_tick/;s/^shadow_tick$/run-phase5-shadow-tick/;s/^export-events$/phase5-export-events/')" "$T/cmds" 2>/dev/null \
    && ok "$n: runs as claude-hub" || no "$n: sg command: $(cat "$T/cmds" 2>/dev/null)"
  rm -f "$T/args"; STUB_ACTIVE=0 run "$n"
  [ ! -e "$T/args" ] && ok "$n: active run skips the tick" || no "$n: active run not skipped"
done <<'L'
builds-tick builds 120 5
planner-tick builds 180 10
review-tick review 300 5
shadow-tick replies 900 5
export-events - 120 5
L
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
