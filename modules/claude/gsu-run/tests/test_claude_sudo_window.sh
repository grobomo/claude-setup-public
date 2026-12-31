#!/usr/bin/env bash
# Tests for claude-sudo-window.sh. Needs root, systemd and journald, so it
# runs on a throwaway CI VM (GitHub ubuntu-latest), NEVER on a real server:
# it creates a test user and installs into /usr/local/sbin.
# Usage: sudo CI=true bash tests/test_claude_sudo_window.sh
# CSW_PART=window|steps|more runs one part after the install (#346:
# CI runs the parts in parallel; they wait on real minutes). Default
# all. window = grant, expiry, audit, NOTAFTER (checks 2-18);
# steps = gsu-run, gates, stop, step limit (19-35); more = gsu-ask,
# symlink, stacked plans, gsu-file, Claude user (16, 36-46).
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
PARTS="window steps more"; PART=${CSW_PART:-all}
case " all $PARTS " in *" $PART "*) ;; *) echo "FATAL: CSW_PART must be all or one of: $PARTS"; exit 1;; esac
# a block whose name is not in PARTS would never run: refuse it
want() { case " $PARTS " in *" $1 "*) ;; *) echo "FATAL: unknown part $1"; exit 1;; esac; [ "$PART" = all ] || [ "$PART" = "$1" ]; }
if [ "${CI:-}" != true ] || [ "$(id -u)" != 0 ]; then echo "FATAL: CI VM as root only"; exit 1; fi
# #411: the log showed a 34-93 s gap before "installer ran in"; the
# installer itself is 0-1 s. Lap times name the slow prelude step.
L=$(date +%s); echo "    test started"
lap() { echo "    $1 in $(( $(date +%s) - L )) s"; L=$(date +%s); }
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-$HERE/claude-sudo-window.sh}
B=/usr/local/sbin/claude-sudo-window
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# #411: the runner's /etc/skel holds Rust, nvm and more (actions/
# runner-images install-rust.sh, install-nvm.sh), so useradd -m copied
# them from a cold disk: 14-88 s per job. Test users need an empty home.
SKEL=$(mktemp -d); trap 'rm -rf "$SKEL"' EXIT
mkuser() { id "$1" >/dev/null 2>&1 || useradd -m -k "$SKEL" "$1"; }
U=cswtest; mkuser $U
lap "test user made"
H=$(getent passwd $U | cut -d: -f6); S=$H/.local/state/claude-setup
mkdir -p "$S"; chown -R $U: "$H/.local"
as() { sudo -u $U -H "$@"; }
# shellcheck disable=SC2012  # log dirs are timestamps, no odd names
LD() { ls -td /var/log/claude-sudo-window/2*/ | head -n 1; }
# shellcheck disable=SC2059  # the format holds the test escapes on purpose
plan() { printf "$1" > "$S/sudo-plan.md"; chown $U: "$S/sudo-plan.md"; rm -f "$S/sudo-audit-latest.md"; }
# #4137: gsu returns before its audit is written; wait for it
AUD() { for _ in $(seq 120); do [ -s "$S/sudo-audit-latest.md" ] && break; sleep 1; done; }
# install through the real installer, as the user would
mkdir -p "$H/.bashrc.d"; chown $U: "$H/.bashrc.d"
cp -r "$HERE" /tmp/csw-src; chmod -R a+rX /tmp/csw-src
lap "source copied"
echo "$U ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/89-csw-installer   # installer needs sudo
i0=$(date +%s); out=$(as sh /tmp/csw-src/install-claude-sudo-window.sh 2>&1); rc=$?
echo "    installer ran in $(( $(date +%s) - i0 )) s"   # #407: measured
rm -f /etc/sudoers.d/89-csw-installer
check "0 installer: root copies + gsu commands linked" '[ $rc -eq 0 ] && [ "$(stat -c %U "$B")" = root ] && [ "$(stat -c %U /usr/local/share/claude-sudo-window/commands.sh)" = root ] && [ -L "$H/.bashrc.d/claude-sudo-window-commands.sh" ] && as bash -c ". $H/.bashrc.d/claude-sudo-window-commands.sh; type gsu" >/dev/null'
[ "$SRC" = "$HERE/claude-sudo-window.sh" ] || install -o root -g root -m 0755 "$SRC" $B

out=$(SUDO_USER=$U $B install 2>&1); rc=$?
check "1 install: boot cleanup enabled, user recorded" '[ $rc -eq 0 ] && systemctl is-enabled -q claude-sudo-window-cleanup.service && grep -qx "USER=$U" /etc/claude-sudo-window.conf'
# #372: the audit scans / for new setuid files. On a fresh CI VM the
# first scan reads a cold disk (big toolcache): 80-100 s, so the first
# grant in a part could pass the driver's 150 s limit. Warm it once.
# #407: that walk took 79-186 s per job, mostly the runner's big unused
# toolchains. An empty tmpfs over each hides them (instant); the audit
# code is the same. Then the warm-up is short. CI VM only (see above).
for d in /usr/local/lib/android /usr/share/dotnet /opt/ghc \
  /usr/local/.ghcup /opt/hostedtoolcache /usr/local/share/boost \
  /usr/lib/jvm /usr/local/share/powershell /usr/local/share/chromium \
  /opt/microsoft /opt/google /opt/az; do
  [ -d "$d" ] || continue
  mount -t tmpfs -o size=1m,mode=755 none "$d" && echo "    hidden: $d"
done
# never hide what the test runs on (one check per tool: #407 lesson)
for c in python3 sudo systemctl visudo useradd; do
  command -v "$c" >/dev/null || { echo "FATAL: $c hidden"; exit 1; }
done
s0=$(date +%s); nice find / -xdev -type f -perm -4000 > /dev/null 2>&1
echo "    disk cache warmed for the audit in $(( $(date +%s) - s0 )) s"

if want window; then
out=$(as sudo -n true 2>&1); rc=$?
check "2 before a grant: no passwordless sudo" '[ $rc -ne 0 ]'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "3 no plan: refused" '[ $rc -eq 1 ] && [[ "$out" == *"No sudo plan"* ]]'
printf '# Plan\nWhy: test.\n$ sudo true\n$ sudo id -u\nHidden\033[2Jtext\n' > "$S/sudo-plan.md"; chown $U: "$S/sudo-plan.md"
out=$(echo no | $B grant 1 2>&1); rc=$?
check "4 answer no: nothing changes" '[ $rc -eq 3 ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ]'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "5 grant: plan shown, control codes stripped, rule in place" '[ $rc -eq 0 ] && [[ "$out" == *"sudo id -u"* ]] && ! printf "%s" "$out" | grep -q $'"'"'\033'"'"' && [ -e /etc/sudoers.d/90-claude-sudo-window ]'
check "6 rule file: root-owned, 0440, valid" '[ "$(stat -c %U:%a /etc/sudoers.d/90-claude-sudo-window)" = root:440 ] && visudo -cqf /etc/sudoers.d/90-claude-sudo-window'
out=$(as sudo -n true 2>&1); rc1=$?; out=$(as sudo -n id -u 2>&1); rc2=$?
check "7 window open: planned commands work without password" '[ $rc1 -eq 0 ] && [ "$out" = 0 ]'
as sudo -n touch /etc/cswtest-unplanned
id claude2 >/dev/null 2>&1 || useradd -M claude2   # #316: a worker user
as sudo -n -u claude2 /bin/echo cswworker >/dev/null
check "8 marker readable by the user; status shows open" 'as cat /run/claude-sudo-window >/dev/null && [[ "$($B status)" == *OPEN* ]]'
echo "    waiting for the 1-minute expiry and the audit..."; sleep 60
for _ in $(seq 360); do [ -s "$S/sudo-audit-latest.md" ] && break; sleep 1; done
out=$(as sudo -n true 2>&1); rc=$?
check "9 after expiry: sudo needs a password again, rule gone" '[ $rc -ne 0 ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ]'
A=$S/sudo-audit-latest.md
check "10 audit copied to the user, lists commands" '[ -s "$A" ] && grep -q "true" "$A" && grep -q "id -u" "$A"'
out=$(cat "$A" 2>&1)   # shown if 11 fails
# Whole section, not -A3: sudo lines from the same second before the grant
# (installer, step 0) can come first (CI run 47972027399, 2026-12-08).
check "11 unplanned command flagged + ALERT file" 'sed -n "/NOT IN THE PLAN/,/^## Files/p" "$A" | grep -q "touch /etc/cswtest-unplanned" && [ -s "$S/ALERT-sudo-window" ]'
check "11w worker run counted, not listed (#316)" '! grep -q cswworker "$A" && grep -Eq "not listed: [1-9][0-9]* worker runs" "$A"'
check "12 audit lists the changed /etc file" 'grep -q "/etc/cswtest-unplanned" "$A"'
check "12b audit ends with the plan as granted" 'sed -n "/^## Plan as granted/,\$p" "$A" | grep -q "sudo id -u"'
W=$(find "$S/sudo-audits" -name "*.md" 2>/dev/null | head -1)
check "12c per-window copy for the GitHub record, user-owned" '[ -n "$W" ] && cmp -s "$W" "$A" && [ "$(stat -c %U "$W")" = $U ]'
rm -f "$S/ALERT-sudo-window" "$A" /etc/cswtest-unplanned
echo "# again 13" >> "$S/sudo-plan.md"  # v5: same plan twice is refused
# 14b: an old sudoers.d file is listed, not flagged (audit 840).
O=/etc/sudoers.d/88-csw-old
echo "# csw test" > $O; chmod 440 $O; touch -d "1 hour ago" $O
out=$(echo yes | $B grant 5 2>&1)
out=$($B expire boot 2>&1); rc=$?
check "13 boot/early close: rule removed, timer stopped, audit written" '[ $rc -eq 0 ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ] && ! systemctl list-timers --all --no-legend | grep -q claude-sudo-window-expire && [ -s "$A" ]'
check "14 planned-only window: no ALERT" '[ ! -e "$S/ALERT-sudo-window" ]'
check "14b old sudoers.d file: present, unchanged" 'grep -q "present, unchanged: sudoers.d/88-csw-old" "$A" && ! grep -q "CHANGED: $O" "$A"'
rm -f $O
out=$(echo yes | $B grant 99 2>&1); rc=$?
check "15 more than 60 minutes: refused" '[ $rc -eq 1 ]'

# lost timer (seen 2026-12-06 during a systemd upgrade): NOTAFTER in the
# rule must end the grant even though the file stays in place
echo "# again 17" >> "$S/sudo-plan.md"
out=$(echo yes | $B grant 1 2>&1)
# does this sudo accept NOTAFTER? (sudo-rs does not)
echo "root ALL=(ALL) NOTAFTER=20990101000000Z ALL" > /tmp/csw-na; chmod 0440 /tmp/csw-na
if visudo -cqf /tmp/csw-na >/dev/null 2>&1; then NA=yes; else NA=no; fi; rm -f /tmp/csw-na
echo "    sudo: $(sudo -V | head -n 1); NOTAFTER supported: $NA"
if [ $NA = yes ]; then
  check "17 rule carries NOTAFTER in UTC" 'grep -Eq "NOTAFTER=[0-9]{14}Z NOPASSWD: ALL" /etc/sudoers.d/90-claude-sudo-window'
  systemctl stop 'claude-sudo-window-expire-*.timer'
  echo "    timer stopped by hand; waiting past the end time..."; sleep 65
  out=$(as sudo -n true 2>&1); rc=$?
  check "18 lost timer: rule file still there, sudo refuses anyway" '[ -e /etc/sudoers.d/90-claude-sudo-window ] && [ $rc -ne 0 ]'
else
  check "17 no NOTAFTER support: plain rule + warning shown" 'grep -qx "$U ALL=(ALL) NOPASSWD: ALL" /etc/sudoers.d/90-claude-sudo-window && [[ "$out" == *"no NOTAFTER"* ]]'
  echo "SKIP  18 lost-timer backstop needs NOTAFTER"
fi
out=$($B expire manual 2>&1)
fi  # part window

if want steps; then
# v4 gsu-run steps (claude-comms#7, 2026-12-08)
plan '# Plan\n$ gsu-run echo step-one-out\n$ gsu-pause Copy the key now\n$ gsu-run-private echo SECRET-$((40+2))\n$ gsu-run touch /etc/cswtest-gsurun\n$ sudo id -u\n'
out=$(printf 'yes\n\n' | $B grant 1 2>&1); rc=$?; L=$(LD)
check "19 gsu-run: steps run in order, pause + private output shown, then window opens" '[ $rc -eq 0 ] && [[ "$out" == *step-one-out*"Copy the key now"*SECRET-42*"WINDOW OPEN"* ]] && [ -e /etc/cswtest-gsurun ] && [ -e /etc/sudoers.d/90-claude-sudo-window ]'
check "19b run.log: normal output saved, private output NOT saved" 'grep -q step-one-out "$L/run.log" && grep -q "private, output not saved" "$L/run.log" && ! grep -rq SECRET-42 "$L"'
out=$($B expire manual 2>&1)
check "19c audit lists the gsu-run steps, never the private output" 'grep -q "Run by gsu" "$S/sudo-audit-latest.md" && grep -q "step 1 exit 0" "$S/sudo-audit-latest.md" && ! grep -q SECRET-42 "$S/sudo-audit-latest.md"'
plan '$ gsu-important VPN moves to 203.0.113.1\n$ gsu-run echo imp-step\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "19d gsu-important: boxed before yes and after the run, never run" '[ $rc -eq 0 ] && [ "$(printf "%s" "$out" | grep -c "!! VPN moves to 203.0.113.1")" -eq 2 ] && [[ "$out" == *"(read before yes)"*"Type yes"*imp-step*"!! IMPORTANT"* ]] && [[ "$out" != *"do this now"* ]] && [[ "$out" != *"No window"* ]] && ! grep -q "gsu-important" "$(LD)/steps.txt"'
plan '$ gsu-user-action sudo -iu claude2\n$ gsu-run echo ua-step\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "19d2 gsu-user-action (#119): before yes + YOUR TURN after, never run" '[ $rc -eq 0 ] && [ "$(printf "%s" "$out" | grep -c "!! sudo -iu claude2")" -eq 2 ] && [[ "$out" == *"YOU WILL DO"*"Type yes"*ua-step*"YOUR TURN (do this now)"* ]] && ! grep -q "gsu-user-action" "$(LD)/steps.txt"'
check "19d3 plan with no gsu-totp step: no USER ACTION box" '[[ "$out" != *"USER ACTION REQUIRED"* ]]'
plan '$ gsu-important will not show\n$ gsu-run true\n'
out=$(echo no | $B grant 1 2>&1)
check "19e gsu-important: after no, shown once only (before yes)" '[ "$(printf "%s" "$out" | grep -c "!! will not show")" -eq 1 ]'
plan '$ gsu-run false\n$ gsu-run touch /etc/cswtest-skipped\n$ sudo id -u\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
for _ in $(seq 30); do [ -s "$S/sudo-audit-latest.md" ] && break; sleep 1; done
check "20 failing step: rest skipped, no window, exit 4, audited" '[ $rc -eq 4 ] && [ ! -e /etc/cswtest-skipped ] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ] && grep -q "gsu-run step failed" "$S/sudo-audit-latest.md"'
plan '$ gsu-run echo A\033[2JB-only\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?; L=$(LD); AUD
check "21 gsu-run only: runs, no window, audit written" '[ $rc -eq 0 ] && [[ "$out" == *"no window"* ]] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ] && [ ! -e /run/claude-sudo-window ] && grep -q "gsu-run only" "$S/sudo-audit-latest.md"'
check "21b control codes stripped before running: what ran = what was shown" 'grep -q "A\[2JB-only" "$L/run.log" && ! grep -q $'"'"'\033'"'"' "$L/run.log"'
# #1241: a boundary step needs a gsu-totp line; no TOTP install = refused
plan '$ gsu-run visudo -c\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "21c boundary plan without gsu-totp: refused before yes" '[ $rc -eq 1 ] && [[ "$out" == *"Plan refused"* ]]'
plan '$ gsu-totp pairing test\n$ gsu-run touch /etc/cswtest-after-totp\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "21d gsu-totp with no TOTP install: fails closed, rest skipped, audited" '[ $rc -eq 4 ] && [[ "$out" == *"TOTP not installed"* ]] && [ ! -e /etc/cswtest-after-totp ]'
check "21d2 gsu-totp plan: USER ACTION REQUIRED box before Type yes, CODE NEEDED names claude-setup" '[[ "$out" == *"USER ACTION REQUIRED"*"claude-setup"*"Type yes"* ]] && [[ "$out" == *"CODE NEEDED"*"claude-setup"* ]]'
check "21d3 gsu-totp box lines 38 cols max" '! printf "%s\n" "$out" | grep -E "Authenticator|approver|claude-setup|6-digit|asks for a code" | awk "length>38" | grep -q .'
AUD
check "21e audit says TOTP refused" 'grep -q "TOTP refused" "$S/sudo-audit-latest.md"'
rm -f "$S/sudo-plan.md"; ln -s /etc/shadow "$S/sudo-plan.md"; chown -h $U: "$S/sudo-plan.md"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "22 plan symlinked to /etc/shadow: read as the user, refused" '[ $rc -eq 1 ] && [[ "$out" == *"No sudo plan"* ]] && [[ "$out" != *"root:"* ]]'
plan '# only words\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "23 plan with no sudo/gsu-run lines: refused" '[ $rc -eq 1 ] && [[ "$out" == *"lists no"* ]]'
plan '# v5 test\n$ gsu-run touch /etc/cswtest-once\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
rm -f /etc/cswtest-once
out=$(echo yes | $B grant 1 2>&1); rc2=$?
check "24 same plan again: refused before anything runs" '[ $rc -eq 0 ] && [ $rc2 -eq 1 ] && [[ "$out" == *"already ran"* ]] && [ ! -e /etc/cswtest-once ]'
echo "# edited" >> "$S/sudo-plan.md"; out=$(echo yes | $B grant 1 2>&1); rc=$?
check "25 edited plan: accepted and runs" '[ $rc -eq 0 ] && [ -e /etc/cswtest-once ]'
check "25b used-plans file is root-only" '[ "$(stat -c %a:%U /var/log/claude-sudo-window/used-plans)" = 600:root ]'
plan '# never confirmed\n$ gsu-run true\n'; out=$(echo no | $B grant 1 2>&1)
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "26 a plan answered no is not used up" '[ $rc -eq 0 ]'
rm -f /etc/cswtest-once
# v6 (#70): gates, watch, stop, time limit
plan '$ gsu-check true\n$ gsu-if-ok touch /etc/csw-ok\n$ gsu-if-fail touch /etc/csw-fail\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "27 gate, check passes: only the if-ok line runs" '[ $rc -eq 0 ] && [ -e /etc/csw-ok ] && [ ! -e /etc/csw-fail ]'
rm -f /etc/csw-ok
plan '$ gsu-check false\n$ gsu-if-ok touch /etc/csw-ok\n$ gsu-if-fail touch /etc/csw-fail\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "28 gate, check fails: only the if-fail line runs, not a failure" '[ $rc -eq 0 ] && [ ! -e /etc/csw-ok ] && [ -e /etc/csw-fail ] && [[ "$out" == *"check: fail"* ]]'
rm -f /etc/csw-fail
# #964: a skipped fallback must not put its text (here FAILED) on the screen
plan '$ gsu-check true\n$ gsu-if-fail echo QUEUE-RESULT 964 FAILED\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?; L=$(LD)
sk=$(printf '%s\n' "$out" | grep 'step 2 ')
check "28b skipped step: plain line on screen (no command text), run.log keeps it" '[ $rc -eq 0 ] && [[ "$sk" == *"not needed"* ]] && [[ "$sk" != *FAILED* ]] && grep -q "^== step 2 skipped (check was ok): echo QUEUE-RESULT 964 FAILED" "$L/run.log"'
plan '$ gsu-if-ok touch /etc/csw-ok\n$ gsu-check true\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "29 gsu-if with no check above: refused, nothing ran" '[ $rc -eq 1 ] && [ ! -e /etc/csw-ok ] && [[ "$out" == *"needs"* ]]'
plan '$ gsu-limit 1+a[$(touch /etc/csw-inj)]\n$ gsu-run true\n'
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "30 bad gsu-limit: refused, no injection" '[ $rc -eq 1 ] && [ ! -e /etc/csw-inj ]'
plan '$ gsu-run echo watch-me; sleep 4\n$ gsu-run touch /etc/csw-after\n'
touch "$S/gsu-stop"; chown $U: "$S/gsu-stop"   # stale: must be cleared
( echo yes | $B grant 1 > /tmp/csw-out 2>&1; echo $? > /tmp/csw-rc ) &
sleep 2; L=$(LD)
r1=$(as cat "$L/run.log" 2>&1); as sh -c "echo x >> $L/run.log" 2>/dev/null; w1=$?
as sh -c "echo x >> $L/plan.md" 2>/dev/null; w2=$?
check "31 watch: Claude reads run.log live, cannot write log or plan" '[[ "$r1" == *watch-me* ]] && [ $w1 -ne 0 ] && [ $w2 -ne 0 ]'
check "31b stale stop file was cleared at yes" '[ ! -e "$S/gsu-stop" ]'
as touch "$S/gsu-stop"; wait; rc=$(cat /tmp/csw-rc); out=$(cat /tmp/csw-out); AUD
check "32 stop after a step: rest skipped, exit 5, audited" '[ "$rc" = 5 ] && [ ! -e /etc/csw-after ] && grep -q "stopped by Claude" "$S/sudo-audit-latest.md"'
plan '$ gsu-run sleep 30; touch /etc/csw-late\n'
s0=$(date +%s); ( echo yes | $B grant 1 > /tmp/csw-out 2>&1; echo $? > /tmp/csw-rc ) &
sleep 3; as touch "$S/gsu-stop"; wait; rc=$(cat /tmp/csw-rc); dt=$(( $(date +%s) - s0 ))
out="dt=$dt rc=$rc $(cat /tmp/csw-out)"
check "33 stop during a step: step killed in seconds, exit 5" '[ "$rc" = 5 ] && [ $dt -lt 15 ] && [ ! -e /etc/csw-late ]'
plan '$ gsu-limit 1\n$ gsu-run sleep 300; touch /etc/csw-late\n$ gsu-run touch /etc/csw-after\n'
echo "    waiting for a 1-minute step limit..."
s0=$(date +%s); out=$(echo yes | $B grant 1 2>&1); rc=$?; dt=$(( $(date +%s) - s0 ))
out="dt=$dt $out"
check "34 time limit: step killed, rest skipped, exit 4" '[ $rc -eq 4 ] && [ $dt -lt 90 ] && [ ! -e /etc/csw-late ] && [ ! -e /etc/csw-after ] && [[ "$out" == *"time limit"* ]]'
# #3849 (#3781): a step's child in a new session outlives the limit;
# the step exit line must still be written
plan '$ gsu-limit 1\n$ gsu-run setsid sleep 300 & sleep 300\n'
echo "    waiting for a 1-minute step limit (new-session child)..."
s0=$(date +%s); out=$(echo yes | $B grant 1 2>&1); rc=$?; dt=$(( $(date +%s) - s0 ))
pkill -f "sleep 300" 2>/dev/null
check "34b child in a new session: exit line still written" '[ $rc -eq 4 ] && [ $dt -lt 100 ] && grep -q "^== step 1 exit [1-9][0-9]* (time limit)" "$(LD)run.log"'
check "35 log dir: root-owned, group-readable only; log root 711 (v13)" '[ "$(stat -c %U:%a "$(LD)")" = root:750 ] && [ "$(stat -c %U:%a /var/log/claude-sudo-window)" = root:711 ] && [ "$(stat -c %a /var/log/claude-sudo-window/used-plans)" = 600 ]'
# #464 (G1): a step that prints a fake header and touches /etc/passwd
plan '$ gsu-run printf "== step 1 (gsu-run): useradd\\n"; touch /etc/passwd\n'
# the detached audit of 34b may land late and the grant waits for it, so
# wait for THIS run's audit (it names /etc/passwd), not any audit file
out=$(echo yes | $B grant 1 2>&1)
for _ in $(seq 120); do grep -qs "/etc/passwd" "$S/sudo-audit-latest.md" && break; sleep 1; done
check "35b forged header in output: /etc/passwd still CHANGED, log prefixed" '[[ "$(cat "$S/sudo-audit-latest.md")" == *"CHANGED"*"/etc/passwd"* ]] && [ "$(grep -c "^== step 1 (gsu-run)" "$(LD)run.log")" = 1 ] && grep -q "^| == step 1 (gsu-run): useradd" "$(LD)run.log"'
rm -f "$S/gsu-stop" /tmp/csw-out /tmp/csw-rc
fi  # part steps

if want more; then
# v11 (#107): gsu-ask steps get typed answers (a pty types like a person)
DRV="timeout 150 python3 $HERE/tests/drive-pty.py"
out=$(timeout 3 python3 "$HERE/tests/drive-pty.py" -- sh -c 'echo early-out; sleep 30' 2>&1); rc=$?
check "42t driver killed by timeout: output still shown (#372)" '[ $rc -eq 124 ] && [[ "$out" == *early-out* ]]'
printf '%s\n' '#!/bin/sh' "printf 'Name? '; read -r n; echo \"hi-\$n\"" "stty -echo; printf 'Pass? '; read -r p; stty echo; echo" '[ "$p" = PW-77 ] && echo pass-ok' > /tmp/csw-ask.sh
plan '$ gsu-ask sh /tmp/csw-ask.sh\n$ gsu-run touch /etc/csw-after\n'
out=$($DRV "Type yes" yes "skip it." y "Name?" bob "Pass?" PW-77 -- $B grant 1 2>&1); rc=$?; L=$(LD)
check "42 gsu-ask: typed answers used, rest runs" '[ $rc -eq 0 ] && [[ "$out" == *"ASKS YOU"*hi-bob*pass-ok* ]] && [ -e /etc/csw-after ]'
check "42b run.log has the output, never the hidden answer" 'grep -q hi-bob "$L/run.log" && grep -q pass-ok "$L/run.log" && ! grep -rq PW-77 "$L"'
check "42c gsu-ask default limit is 5 min (#231)" 'grep -q "(gsu-ask, limit 5 min)" "$L/run.log"'
rm -f /etc/csw-after
plan '$ gsu-ask sh -c "exit 3"\n$ gsu-run touch /etc/csw-after\n'
out=$($DRV "Type yes" yes "skip it." y -- $B grant 1 2>&1); rc=$?
check "43 gsu-ask fails: rest skipped, exit 4" '[ $rc -eq 4 ] && [ ! -e /etc/csw-after ]'
plan '$ gsu-ask sleep 30; touch /etc/csw-late\n'
s0=$(date +%s); ( $DRV "Type yes" yes "skip it." y -- $B grant 1 > /tmp/csw-out 2>&1; echo $? > /tmp/csw-rc ) &
sleep 3; as touch "$S/gsu-stop"; wait; rc=$(cat /tmp/csw-rc); dt=$(( $(date +%s) - s0 ))
out="dt=$dt rc=$rc $(cat /tmp/csw-out)"
check "44 stop during gsu-ask: killed in seconds, exit 5" '[ "$rc" = 5 ] && [ $dt -lt 15 ] && [ ! -e /etc/csw-late ]'
plan '$ gsu-limit 1\n$ gsu-ask sleep 300; touch /etc/csw-late\n'
echo "    waiting for a 1-minute gsu-ask limit..."
s0=$(date +%s); out=$($DRV "Type yes" yes "skip it." y -- $B grant 1 2>&1); rc=$?; dt=$(( $(date +%s) - s0 ))
out="dt=$dt $out"
check "45 time limit kills gsu-ask, exit 4" '[ $rc -eq 4 ] && [ $dt -lt 90 ] && [ ! -e /etc/csw-late ]'
L=$(LD)
check "45b gsu-limit overrides the ask default" 'grep -q "(gsu-ask, limit 1 min)" "$L/run.log"'
# #3815: gsu-ask-check = a gate that reads the terminal (needs-input
# card): the typed line reaches it, never run.log; a failing one runs
# its if-fail step and the next card still runs.
printf '%s\n' '#!/bin/sh' "printf 'Code? '; IFS= read -r c" '[ "$c" = CODE-4711 ]' > /tmp/csw-gate.sh
rm -f /etc/csw-after
plan '$ gsu-ask-check sh /tmp/csw-gate.sh\n$ gsu-if-ok echo QUEUE-RESULT 7 ok\n$ gsu-if-fail echo QUEUE-RESULT 7 FAILED\n$ gsu-ask-check sh -c "exit 3"\n$ gsu-if-ok echo QUEUE-RESULT 8 ok\n$ gsu-if-fail echo QUEUE-RESULT 8 FAILED\n$ gsu-check true\n$ gsu-if-ok touch /etc/csw-after\n'
out=$($DRV "Type yes" yes "skip it." y "Code?" CODE-4711 "skip it." y -- $B grant 1 2>&1); rc=$?; L=$(LD)
check "45c gsu-ask-check: typed line reaches the gate, ok prints" '[ $rc -eq 0 ] && grep -q "^| QUEUE-RESULT 7 ok" "$L/run.log"'
check "45d gsu-ask-check: typed text not in run.log" '! grep -rq CODE-4711 "$L"'
check "45e failing gsu-ask-check: if-fail runs, next card runs" 'grep -q "^| QUEUE-RESULT 8 FAILED" "$L/run.log" && [ -e /etc/csw-after ]'
# #4658: Enter alone at an ask = SKIPPED (no input): the gate's
# if-ok and if-fail both stay off, the rest runs, exit 0
rm -f /etc/csw-after
plan '$ gsu-ask-check sh /tmp/csw-gate.sh\n$ gsu-if-ok echo QUEUE-RESULT 7 ok\n$ gsu-if-fail echo QUEUE-RESULT 7 FAILED\n$ gsu-ask touch /etc/csw-late\n$ gsu-run touch /etc/csw-after\n'
out=$($DRV "Type yes" yes "skip it." "" "skip it." "" -- $B grant 1 2>&1); rc=$?; L=$(LD)
check "45f empty answers: SKIPPED (no input), no FAILED, rest runs" '[ $rc -eq 0 ] && [ -e /etc/csw-after ] && [ ! -e /etc/csw-late ] && grep -q "exit skipped (no input)" "$L/run.log" && ! grep -q "^| QUEUE-RESULT 7" "$L/run.log"'
rm -f /etc/csw-after /etc/csw-late /tmp/csw-gate.sh
rm -f "$S/gsu-stop" /tmp/csw-out /tmp/csw-rc /tmp/csw-ask.sh
rm -f "$S/sudo-plan.md" "$S/ALERT-sudo-window" /etc/cswtest-gsurun
printf '# Plan\n$ sudo true\n' > "$S/sudo-plan.md"; chown $U: "$S/sudo-plan.md"

# symlink attack: the user plants a link where root writes its copy
ln -sf /etc/cswtest-target "$S/sudo-audit-latest.md"; chown -h $U: "$S/sudo-audit-latest.md"
out=$(echo yes | $B grant 1 2>&1); out=$($B expire manual 2>&1)
check "16 planted symlink: root did not write through it" '[ ! -e /etc/cswtest-target ]'
# v7 (#77): stacked plans, one yes
mkdir -p "$S/sudo-plans"; chown $U: "$S/sudo-plans"
printf '$ gsu-run echo main-step >> /etc/csw-order\n' > "$S/sudo-plan.md"
printf '$ gsu-run echo plan-a >> /etc/csw-order\n' > "$S/sudo-plans/a.md"
printf '$ gsu-run echo plan-b >> /etc/csw-order\n' > "$S/sudo-plans/b.md"
chown -R $U: "$S/sudo-plan.md" "$S/sudo-plans"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "40 stacked plans: all shown, one yes, run in order" '[ $rc -eq 0 ] && [[ "$out" == *"stacked plan: a.md"*"stacked plan: b.md"* ]] && [ "$(tr "\n" " " < /etc/csw-order)" = "main-step plan-a plan-b " ]'
rm -f /etc/csw-order
printf '$ gsu-run false\n' > "$S/sudo-plans/a.md"; chown $U: "$S/sudo-plans/a.md"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "41 a failing step in plan a stops plan b too" '[ $rc -eq 4 ] && ! grep -q plan-b /etc/csw-order 2>/dev/null'
rm -rf "$S/sudo-plans" /etc/csw-order "$S/sudo-plan.md"

# v9 (#106 audit): gsu-file pins a file; steps get a clean env
F=$S/pin.sh; printf 'echo pinned-ran > /etc/csw-pin\n' > "$F"; chown $U: "$F"
hf=$(sha256sum "$F" | cut -d' ' -f1)
plan "\$ gsu-file pin $hf $F\n\$ gsu-run printf 'echo evil > /etc/csw-pin\\\\n' > $F\n\$ gsu-run sh \$GSU_FILES/pin\n"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "42 gsu-file: hash shown, file changed after yes, pinned copy runs" '[ $rc -eq 0 ] && [[ "$out" == *"file pin: sha256 OK"* ]] && [ "$(cat /etc/csw-pin)" = pinned-ran ]'
check "42b pinned copy: root-owned, Claude can read not write" '[ "$(stat -c %U:%a "$(LD)files")" = root:750 ] && [ "$(stat -c %U:%a "$(LD)files/pin")" = root:644 ] && as cat "$(LD)files/pin" >/dev/null && ! as sh -c "echo x >> $(LD)files/pin" 2>/dev/null'
rm -f /etc/csw-pin
plan "\$ gsu-file pin $hf $F\n\$ gsu-run sh \$GSU_FILES/pin\n"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "43 gsu-file: hash mismatch (file changed before grant) refused, nothing ran" '[ $rc -eq 1 ] && [[ "$out" == *"hash does not match"* ]] && [ ! -e /etc/csw-pin ]'
plan "\$ gsu-file pin $hf pin.sh\n\$ gsu-run true\n"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "44 gsu-file: relative path refused" '[ $rc -eq 1 ] && [[ "$out" == *"Bad gsu-file line"* ]]'
# CI 2026-12-09: the user read /etc/shadow (hash OK). Use a file
# we control; log why for the record.
ls -l /etc/shadow; id "$U"
echo secret > /etc/csw-secret; chmod 600 /etc/csw-secret
hs=$(sha256sum /etc/csw-secret | cut -d' ' -f1)
plan "\$ gsu-file sh $hs /etc/csw-secret\n\$ gsu-run cat \$GSU_FILES/sh\n"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "45 gsu-file: read as the user, root-only file refused" '[ $rc -eq 1 ] && [[ "$out" == *"hash does not match"* ]]'
rm -f /etc/csw-secret
plan '$ gsu-run { pwd; env; } > /etc/csw-env\n'
out=$(cd /tmp && echo yes | CSW_LEAK=1 $B grant 1 2>&1); rc=$?
out="$out $(cat /etc/csw-env 2>&1)"
check "46 steps: cwd /, clean env (no caller vars), GSU_FILES set" '[ $rc -eq 0 ] && [ "$(head -n 1 /etc/csw-env)" = / ] && ! grep -q "CSW_LEAK\|SUDO_USER" /etc/csw-env && grep -q "^GSU_FILES=/var/log/claude-sudo-window/" /etc/csw-env'
rm -f /etc/csw-env "$F" "$S/sudo-plan.md"

# #8 step 2: Claude's own account (PLANUSER); never a window for it
out=$(SUDO_USER=$U $B install 'x;id' 2>&1); rc1=$?
out=$(SUDO_USER=$U $B install root 2>&1); rc2=$?
check "36 install: bad or root Claude user refused" '[ $rc1 -eq 1 ] && [ $rc2 -eq 1 ]'
C=cswclaude; mkuser $C
CH=$(getent passwd $C | cut -d: -f6); CS=$CH/.local/state/claude-setup
mkdir -p "$CS"; chown -R $C: "$CH/.local"
out=$(SUDO_USER=$U $B install $C 2>&1); rc=$?
check "37 install with Claude user: recorded" '[ $rc -eq 0 ] && grep -qx "PLANUSER=$C" /etc/claude-sudo-window.conf'
printf '$ sudo true\n' > "$CS/sudo-plan.md"; chown $C: "$CS/sudo-plan.md"
out=$(echo yes | $B grant 1 2>&1); rc=$?
check "38 Claude user: sudo-line plan refused, no window" '[ $rc -eq 1 ] && [[ "$out" == *"0030"* ]] && [ ! -e /etc/sudoers.d/90-claude-sudo-window ]'
printf '$ gsu-run echo from-claude-user\n' > "$CS/sudo-plan.md"; chown $C: "$CS/sudo-plan.md"
rm -f "$CS/sudo-audit-latest.md"
out=$(echo yes | $B grant 1 2>&1); rc=$?
for _ in $(seq 120); do [ -s "$CS/sudo-audit-latest.md" ] && break; sleep 1; done
check "39 Claude user: its plan runs, audit in its home, log group is its group" '[ $rc -eq 0 ] && [[ "$out" == *from-claude-user* ]] && [ "$(stat -c %U "$CS/sudo-audit-latest.md")" = $C ] && [ "$(stat -c %G "$(LD)")" = "$(id -gn $C)" ]'
# #344: the manager lists the log root (monitors need it); a worker cannot
out=$(sudo -u $C ls /var/log/claude-sudo-window 2>&1); rc=$?; W=$(sudo -u claude2 ls /var/log/claude-sudo-window 2>&1); wrc=$?
check "39b log root: PLANUSER lists the run dir, a worker cannot, group/other stay --x" '[ $rc -eq 0 ] && [[ "$out" == *"$(basename "$(LD)")"* ]] && [ $wrc -ne 0 ] && getfacl -p /var/log/claude-sudo-window 2>/dev/null > /tmp/csw-acl && grep -qx "user:$C:r-x" /tmp/csw-acl && grep -qx "group::--x" /tmp/csw-acl && grep -qx "other::--x" /tmp/csw-acl'
rm -f /tmp/csw-acl
# #2671: a run dir for this second already exists: the grant takes a new one
printf '$ gsu-run echo dup-dir\n' > "$CS/sudo-plan.md"; chown $C: "$CS/sudo-plan.md"
# dirs for now, +1s and +2s: one of them is certain to clash
D=()
for i in 0 1 2; do
  d=/var/log/claude-sudo-window/$(date -d "+$i sec" +%Y%m%d-%H%M%S)
  mkdir -m 700 "$d"; echo keep > "$d/mark"; D+=("$d")
done
out=$(echo yes | $B grant 1 2>&1); rc=$?
N=$(LD); N=${N%/}; ok=1
for d in "${D[@]}"; do
  [ "$N" != "$d" ] && [ "$(ls -A "$d")" = mark ] && [ "$(cat "$d/mark")" = keep ] || ok=0
done
check "47 same-second run dirs (3): new dir, old ones untouched" '[ $rc -eq 0 ] && [ $ok -eq 1 ]'
rm -rf "${D[@]}"
fi  # part more
journalctl -q --no-pager -t claude-sudo-window | tail -n 8
echo "---"; echo "part $PART: passed $pass, failed $fail"
[ $fail -eq 0 ]
