#!/usr/bin/env bash
# Tests the unit part of install-continuous-work.sh (install + undo)
# in a fake HOME with a fake systemctl (no real user session needed).
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
I=$HERE/install-continuous-work.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export HOME=$T RUN_USER_DIR=$T/none STATE_DIR=$T/state CLAUDE_SETTINGS=$T/settings.json JUDGE=0
mkdir -p "$T/bin"; export PATH=$T/bin:$PATH
printf '#!/bin/sh\necho "$*" >> "%s/sysctl.log"\ncase "$*" in *is-enabled*) echo enabled;; *is-active*) echo active;; esac\nexit 0\n' "$T" > "$T/bin/systemctl"
chmod +x "$T/bin/systemctl"
U=$T/.config/systemd/user
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$U/claude-work.timer.d"; printf "[Timer]\nOnUnitActiveSec=1min\n" > "$U/claude-work.timer.d/10-every-minute.conf"
out=$(sh "$I" install 2>&1); rc=$?
check "1 install exits 0" '[ $rc -eq 0 ]'
check "1b install removes the old every-minute drop-in (#3865)" '[ ! -e "$U/claude-work.timer.d" ]'
check "3 old units still installed" 'for n in claude-work claude-wake; do [ -s "$U/$n.service" ] && [ -s "$U/$n.timer" ] || exit 1; done'
check "2a upgrade disables both folded timers, no unit left (#1890)" 'for n in office-watchdog watch-verify; do grep -q "disable --now $n.timer" "$T/sysctl.log" && [ ! -e "$U/$n.timer" ] && [ ! -e "$U/$n.service" ] && ! grep -q "enable --now $n.timer" "$T/sysctl.log" || exit 1; done'
check "2b weekly note: job on in weekly-report.timer (#1864)" '[ -e "$T/.config/claude-setup/weekly-report.d/weekly-process-note" ] && [ -s "$U/weekly-report.timer" ] && [ ! -e "$U/weekly-process-note.timer" ] && grep -q "enable --now weekly-report.timer" "$T/sysctl.log"'
check "2c task-line-writer is a clock job now: no unit copied, not enabled (#2590)" '[ ! -e "$U/task-line-writer.timer" ] && [ ! -e "$U/task-line-writer.service" ] && ! grep -q "enable --now task-line-writer.timer" "$T/sysctl.log"'
check "2e cleanups unit installed, runs flock + runner, minutely, enabled; old archive-done/log-memory-hogs not enabled (#1861)" '[ -s "$U/cleanups.timer" ] && [ -s "$U/cleanups-failed.service" ] && ! grep -q "%h/claude-setup" "$U/cleanups.service" && grep -q "^ExecStart=/usr/bin/flock -n .*/modules/monitoring/cleanups/run-cleanups.sh$" "$U/cleanups.service" && grep -q "enable --now cleanups.timer" "$T/sysctl.log" && ! grep -q "enable --now archive-done-cards.timer" "$T/sysctl.log" && ! grep -q "enable --now log-memory-hogs.timer" "$T/sysctl.log"'
check "2f old folded timers disabled on install (#1874)" 'for n in snapshot-disk-fill log-memory-hogs check-disk-usage archive-done-cards clean-claude-scratch prune-podman-images; do grep -q "disable --now $n.timer" "$T/sysctl.log" || exit 1; done'
check "2f ux-walk timer is not installed (clock job, #2591)" '[ ! -e "$U/ux-walk.timer" ] && ! grep -q "enable --now ux-walk.timer" "$T/sysctl.log"'
check "2g ux-walk-trigger timer is not installed (clock job, #2606)" '[ ! -e "$U/ux-walk-trigger.timer" ] && ! grep -q "enable --now ux-walk-trigger.timer" "$T/sysctl.log"'
check "2h alarm-agent timer is not installed (clock job, #2599)" '[ ! -e "$U/alarm-agent.timer" ] && ! grep -q "enable --now alarm-agent.timer" "$T/sysctl.log"'
check "2j qa-notes timer is not installed (clock job, #2605)" '[ ! -e "$U/qa-notes.timer" ] && ! grep -q "enable --now qa-notes.timer" "$T/sysctl.log"'
check "2k merge-sweep units: script path real, env file, every 2 min, enabled (#1553)" '[ -s "$U/claude-merge-sweep.timer" ] && ! grep -q "%h/claude-setup" "$U/claude-merge-sweep.service" && [ -f "$(sed -n "s/^ExecStart=\/bin\/sh //p" "$U/claude-merge-sweep.service")" ] && grep -q "^EnvironmentFile=-.*claude-wake.env$" "$U/claude-merge-sweep.service" && grep -q "^OnUnitActiveSec=2min$" "$U/claude-merge-sweep.timer" && grep -q "enable --now claude-merge-sweep.timer" "$T/sysctl.log"'
check "9j install: gh-limit-alert is no longer a timer; its old unit is removed (#1948)" 'grep "disable --now gh-limit-alert.timer" "$T/sysctl.log" >/dev/null && ! grep -q "enable --now gh-limit-alert.timer" "$T/sysctl.log" && [ ! -e "$U/gh-limit-alert.timer" ]' 
check "2l flow timer is not installed or enabled (clock job, #2581)" '[ ! -e "$U/claude-flow.timer" ] && [ ! -e "$U/claude-flow.service" ] && ! grep -q "enable --now claude-flow.timer" "$T/sysctl.log"'
out=$(sh "$I" undo 2>&1); rc=$?
check "8 undo exits 0" '[ $rc -eq 0 ]'
check "9 undo disables the old watchdog timer" 'grep "disable --now" "$T/sysctl.log" | grep -q office-watchdog.timer'
check "9b undo turns the weekly note job off" '[ ! -e "$T/.config/claude-setup/weekly-report.d/weekly-process-note" ]'
check "9c undo disables the task-line timer" 'grep "disable --now" "$T/sysctl.log" | grep -q task-line-writer.timer'
check "9e undo disables the archive-done timer" 'grep "disable --now" "$T/sysctl.log" | grep -q archive-done-cards.timer'
check "9g undo disables and removes the ux-walk-trigger units" 'grep "disable --now" "$T/sysctl.log" | grep -q ux-walk-trigger.timer && [ ! -e "$U/ux-walk-trigger.service" ] && [ ! -e "$U/ux-walk-trigger.timer" ]'
check "9f undo disables the ux-walk timer" 'grep "disable --now" "$T/sysctl.log" | grep -q ux-walk.timer'
check "9h undo disables and removes the alarm-agent units" 'grep "disable --now" "$T/sysctl.log" | grep -q alarm-agent.timer && [ ! -e "$U/alarm-agent.service" ] && [ ! -e "$U/alarm-agent.timer" ]'
check "9i undo disables and removes the merge-sweep units (#1553)" 'grep "disable --now" "$T/sysctl.log" | grep -q claude-merge-sweep.timer && [ ! -e "$U/claude-merge-sweep.service" ] && [ ! -e "$U/claude-merge-sweep.timer" ]'
check "9i undo disables the retired qa-notes timer (#2605)" 'grep "disable --now" "$T/sysctl.log" | grep -q qa-notes.timer && [ ! -e "$U/qa-notes.timer" ]'
check "9k cleanups runs the gh-limit-alert job every 10 min (#1948)" 'grep -q "^gh-limit-alert 600 3m .*tools/alert-gh-limit$" "$HERE/../../monitoring/cleanups/run-cleanups.sh"'
check "9j install: gh-limit-alert is no longer a timer; its old unit is removed (#1948)" 'grep "disable --now gh-limit-alert.timer" "$T/sysctl.log" >/dev/null && ! grep -q "enable --now gh-limit-alert.timer" "$T/sysctl.log" && [ ! -e "$U/gh-limit-alert.timer" ]' 
check "9l undo keeps folded weekly-report jobs (#2871)" '[ -e "$T/.config/claude-setup/weekly-report.d/claude-usage-report" ]'
# after undo: exactly the 3 weekly-report units, and in weekly-report.d
# exactly the retired-units.d jobs folded into weekly-report.timer (#2871)
WD=$T/.config/claude-setup/weekly-report.d
want_wd=$(awk '$2=="weekly-report.timer"{print $1}' "$HERE"/retired-units.d/* | sort | tr '\n' ' ')
C10='[ "$(ls -A "$U" | tr "\n" " ")" = "weekly-report-failed.service weekly-report.service weekly-report.timer " ] && [ "$(ls -A "$WD" | sort | tr "\n" " ")" = "$want_wd" ]'
check "10 undo leaves only the weekly-report units and folded jobs" "$C10"
touch "$U/weekly-report-x.timer"
check "10m mutation: a stray weekly-report-x.timer fails check 10" "! { $C10; }"
rm -f "$U/weekly-report-x.timer"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
