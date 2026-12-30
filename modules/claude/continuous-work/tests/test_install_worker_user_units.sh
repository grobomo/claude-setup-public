#!/bin/bash
# Tests install-worker-user-units.sh (#1202) with a temp HOME and a
# fake systemctl: first run copies + reloads + enables; second run is
# a no-op; a changed unit file is copied again; a bad line is a FAIL
# line, never a non-zero exit.
set -u
H=$(cd "$(dirname "$0")/.." && pwd)
S=$H/install-worker-user-units.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/repo/modules/claude/continuous-work" "$T/repo/m/x" "$T/bin" "$T/home"
echo "clean-own-tmp modules/system/maintenance" >"$T/repo/modules/claude/continuous-work/worker-user-units.txt"
mkdir -p "$T/repo/modules/system/maintenance"
for e in service timer; do echo "$e v1" >"$T/repo/modules/system/maintenance/clean-own-tmp.$e"; done
cat >"$T/bin/systemctl" <<G
#!/bin/sh
echo "\$*" >>"$T/sc.log"
case "\$*" in *is-enabled*) [ -f "$T/enabled" ] ;; *enable*) touch "$T/enabled" ;; esac
G
chmod +x "$T/bin/systemctl"
fails=0
chk() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
run() { : >"$T/sc.log"; HOME=$T/home XDG_CONFIG_HOME='' REPO=$T/repo SYSTEMCTL=$T/bin/systemctl sh "$S" >"$T/out"; echo $? >"$T/rc"; }
export U=$T/home/.config/systemd/user
run
chk "real list no longer installs the folded clean-own-tmp (#1986)" '! grep -q "^clean-own-tmp " "$H/worker-user-units.txt"'
chk "first run: both files copied" 'cmp -s "$U/clean-own-tmp.timer" "$T/repo/modules/system/maintenance/clean-own-tmp.timer" && test -f "$U/clean-own-tmp.service"'
chk "first run: reload + enable --now timer" 'grep -q "daemon-reload" "$T/sc.log" && grep -q "enable --now clean-own-tmp.timer" "$T/sc.log"'
chk "first run: one log line" '[ "$(cat "$T/out")" = "user-units: clean-own-tmp enabled clean-own-tmp.timer (copied clean-own-tmp.service,clean-own-tmp.timer)" ]'
run
chk "second run: no reload, no enable, ok line" '! grep -q "daemon-reload\|enable --now" "$T/sc.log" && [ "$(cat "$T/out")" = "user-units: clean-own-tmp ok" ]'
echo "service v2" >"$T/repo/modules/system/maintenance/clean-own-tmp.service"
run
chk "changed service: copied + reload" 'grep -q "service v2" "$U/clean-own-tmp.service" && grep -q daemon-reload "$T/sc.log" && grep -q "ok (copied clean-own-tmp.service)" "$T/out"'
printf 'nope m/x\nevil ../../etc\n' >>"$T/repo/modules/claude/continuous-work/worker-user-units.txt"
run
chk "missing unit and bad path: FAIL lines, exit 0" 'grep -q "FAIL nope" "$T/out" && grep -q "FAIL bad line evil" "$T/out" && [ "$(cat "$T/rc")" = 0 ]'
# #2548: retire units named in retired-units.d; others stay
RL=$T/repo/modules/claude/continuous-work/retired-units.d
mkdir -p "$RL"; rm -f "$RL"/*
printf 'old-job cleanups.timer 2548\n' >"$RL/old-job"
sed -i '/^nope\|^evil/d' "$T/repo/modules/claude/continuous-work/worker-user-units.txt"
for e in service timer; do echo x >"$U/old-job.$e"; echo y >"$U/keep-job.$e"; done
run
chk "retire: disable --now logged" 'grep -q "disable --now old-job.timer" "$T/sc.log" && grep -q daemon-reload "$T/sc.log"'
chk "retire: both files gone" '! test -e "$U/old-job.timer" && ! test -e "$U/old-job.service"'
chk "retire: one log line" '[ "$(grep -c "old-job" "$T/out")" = 1 ] && grep -qx "user-units: old-job retired (#2548)" "$T/out"'
chk "retire: unit not on list stays" 'test -f "$U/keep-job.timer" && test -f "$U/keep-job.service" && ! grep -q keep-job "$T/sc.log"'
run
chk "retire: second run prints nothing for it, no reload" '! grep -q old-job "$T/out" && ! grep -q "old-job\|daemon-reload" "$T/sc.log"'
# #1825: a failing enable shows why (last stderr line, max 200 chars), exit 0
cat >"$T/bin/systemctl-bad" <<G
#!/bin/sh
case "\$*" in *is-enabled*) exit 1 ;; *enable*) echo "first line" >&2; echo "Failed to enable unit: Unit file clean-own-tmp.timer does not exist." >&2; exit 1 ;; esac
G
chmod +x "$T/bin/systemctl-bad"
rm -f "$U"/clean-own-tmp.* "$T/enabled"
HOME=$T/home XDG_CONFIG_HOME='' REPO=$T/repo SYSTEMCTL=$T/bin/systemctl-bad sh "$S" >"$T/out"; echo $? >"$T/rc"
chk "enable fails: FAIL line carries the last stderr line, exit 0" 'grep -q "FAIL clean-own-tmp: enable --now clean-own-tmp.timer: Failed to enable unit: Unit file clean-own-tmp.timer does not exist.$" "$T/out" && ! grep -q "first line" "$T/out" && [ "$(cat "$T/rc")" = 0 ]'
cat >"$T/bin/systemctl-long" <<G
#!/bin/sh
case "\$*" in *is-enabled*) exit 1 ;; *enable*) printf 'x%.0s' \$(seq 1 300) >&2; exit 1 ;; esac
G
chmod +x "$T/bin/systemctl-long"
HOME=$T/home XDG_CONFIG_HOME='' REPO=$T/repo SYSTEMCTL=$T/bin/systemctl-long sh "$S" >"$T/out"
chk "long message cut to 200 chars" '[ "$(grep -o "x*$" "$T/out" | head -1 | wc -c)" = 201 ]'
[ "$fails" = 0 ] && echo "ALL PASS" || { echo "$fails FAILED"; exit 1; }
