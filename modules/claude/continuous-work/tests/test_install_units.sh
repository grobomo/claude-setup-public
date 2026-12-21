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
out=$(sh "$I" install 2>&1); rc=$?
check "1 install exits 0" '[ $rc -eq 0 ]'
check "2 watchdog service + timer copied" '[ -s "$U/office-watchdog.service" ] && [ -s "$U/office-watchdog.timer" ]'
check "3 old units still installed" 'for n in claude-work claude-wake secretary github-review; do [ -s "$U/$n.service" ] && [ -s "$U/$n.timer" ] || exit 1; done'
check "4 service path points at the real script, no %h/claude-setup left" 'grep -q "^ExecStart=.*/modules/claude/office-watchdog/check-office.py" "$U/office-watchdog.service" && [ -f "$(sed -n "s/.* \(\/[^ ]*check-office.py\)$/\1/p" "$U/office-watchdog.service")" ] && ! grep -q "%h/claude-setup" "$U/office-watchdog.service"'
check "5 service runs under flock -n" 'grep -q "^ExecStart=/usr/bin/flock -n " "$U/office-watchdog.service"'
check "6 timer every 5 min" 'grep -q "^OnUnitActiveSec=5min" "$U/office-watchdog.timer"'
check "7 timer enabled with --now" 'grep -q "enable --now office-watchdog.timer" "$T/sysctl.log"'
check "2b weekly note units copied, wrapper path real, timer enabled" '[ -s "$U/weekly-process-note.service" ] && [ -s "$U/weekly-process-note.timer" ] && ! grep -q "%h/claude-setup" "$U/weekly-process-note.service" && [ -f "$(sed -n "s/^ExecStart=\/bin\/sh //p" "$U/weekly-process-note.service")" ] && grep -q "enable --now weekly-process-note.timer" "$T/sysctl.log"'
check "2c task-line units copied, script path real, every 5 min, enabled (#545)" '[ -s "$U/task-line-writer.timer" ] && ! grep -q "%h/claude-setup" "$U/task-line-writer.service" && [ -f "$(sed -n "s/^ExecStart=\/usr\/bin\/python3 -I //p" "$U/task-line-writer.service")" ] && grep -q "^OnUnitActiveSec=5min" "$U/task-line-writer.timer" && grep -q "enable --now task-line-writer.timer" "$T/sysctl.log"'
check "2d needs-you sweep units copied, script path real, hourly, enabled (#575)" '[ -s "$U/sweep-needs-you.timer" ] && ! grep -q "%h/claude-setup" "$U/sweep-needs-you.service" && [ -f "$(sed -n "s/^ExecStart=\/usr\/bin\/python3 -I //p" "$U/sweep-needs-you.service")" ] && grep -q "^OnUnitActiveSec=1h" "$U/sweep-needs-you.timer" && grep -q "enable --now sweep-needs-you.timer" "$T/sysctl.log"'
check "2e cleanups unit installed, runs flock + runner, minutely, enabled; old archive-done/log-memory-hogs not enabled (#1861)" '[ -s "$U/cleanups.timer" ] && [ -s "$U/cleanups-failed.service" ] && ! grep -q "%h/claude-setup" "$U/cleanups.service" && grep -q "^ExecStart=/usr/bin/flock -n .*/modules/monitoring/cleanups/run-cleanups.sh$" "$U/cleanups.service" && grep -q "enable --now cleanups.timer" "$T/sysctl.log" && ! grep -q "enable --now archive-done-cards.timer" "$T/sysctl.log" && ! grep -q "enable --now log-memory-hogs.timer" "$T/sysctl.log"'
check "2f old folded timers disabled on install (#1874)" 'for n in snapshot-disk-fill log-memory-hogs check-disk-usage archive-done-cards clean-claude-scratch prune-podman-images; do grep -q "disable --now $n.timer" "$T/sysctl.log" || exit 1; done'
check "2f ux-walk units: tool path real, Mon 09:00 Chicago, enabled (#961)" '[ -s "$U/ux-walk.timer" ] && ! grep -q "%h/claude-setup" "$U/ux-walk.service" && [ -x "$(sed -n "s/^ExecStart=\/bin\/bash \([^ ]*file-ux-walk-card\) --weekly$/\1/p" "$U/ux-walk.service")" ] && grep -q "^OnCalendar=Mon .*09:00:00 America/Chicago" "$U/ux-walk.timer" && grep -q "enable --now ux-walk.timer" "$T/sysctl.log"'
check "2g ux-walk-trigger units: trigger path real, role-agents path real, hourly, enabled (#1057)" '[ -s "$U/ux-walk-trigger.timer" ] && ! grep -q "%h/claude-setup" "$U/ux-walk-trigger.service" && [ -f "$(sed -n "s/^ExecStart=.* -I \([^ ]*trigger-role-agent.py\) ux$/\1/p" "$U/ux-walk-trigger.service")" ] && grep -q "^ConditionPathExists=.*/role-agents/roles/ux.md$" "$U/ux-walk-trigger.service" && grep -q "^OnUnitActiveSec=1h" "$U/ux-walk-trigger.timer" && grep -q "enable --now ux-walk-trigger.timer" "$T/sysctl.log"'
check "2i ux-walk-trigger keeps its off switches on by default (#1291)" 'grep -q "^Environment=UX_WALKER_ENABLED=1$" "$U/ux-walk-trigger.service" && grep -q "^Environment=UX_MAX_CARDS=3$" "$U/ux-walk-trigger.service"'
check "2h alarm-agent units: script path real, dry run kept, every 10 min, enabled (#1225)"  '[ -s "$U/alarm-agent.timer" ] && ! grep -q "%h/claude-setup" "$U/alarm-agent.service" && [ -f "$(sed -n "s/^ExecStart=.* -I \(.*run-alarm-agent.py\)$/\1/p" "$U/alarm-agent.service")" ] && grep -q "^Environment=ALARM_AGENT_FILE=0$" "$U/alarm-agent.service" && grep -q "^OnUnitActiveSec=10min" "$U/alarm-agent.timer" && grep -q "enable --now alarm-agent.timer" "$T/sysctl.log"'
check "2j qa-notes units: tool path real, --hourly, every 10 min, 600 s, enabled (#1378)" '[ -s "$U/qa-notes.timer" ] && ! grep -q "%h/claude-setup" "$U/qa-notes.service" && [ -f "$(sed -n "s/^ExecStart=\/usr\/bin\/python3 -I \(.*write-qa-notes\) --hourly$/\1/p" "$U/qa-notes.service")" ] && grep -q "^TimeoutStartSec=600$" "$U/qa-notes.service" && grep -q "^OnUnitActiveSec=10min$" "$U/qa-notes.timer" && grep -q "enable --now qa-notes.timer" "$T/sysctl.log"'
check "2k merge-sweep units: script path real, env file, every 2 min, enabled (#1553)" '[ -s "$U/claude-merge-sweep.timer" ] && ! grep -q "%h/claude-setup" "$U/claude-merge-sweep.service" && [ -f "$(sed -n "s/^ExecStart=\/bin\/sh //p" "$U/claude-merge-sweep.service")" ] && grep -q "^EnvironmentFile=-.*claude-wake.env$" "$U/claude-merge-sweep.service" && grep -q "^OnUnitActiveSec=2min$" "$U/claude-merge-sweep.timer" && grep -q "enable --now claude-merge-sweep.timer" "$T/sysctl.log"'
check "9j install: gh-limit-alert unit runs tools/alert-gh-limit, every 10 min, enabled (#1582)" '[ -f "$(sed -n "s/^ExecStart=.* //p" "$U/gh-limit-alert.service")" ] && ! grep -q "%h/claude-setup" "$U/gh-limit-alert.service" && grep -q "^OnUnitActiveSec=10min$" "$U/gh-limit-alert.timer" && grep -q "enable --now gh-limit-alert.timer" "$T/sysctl.log"'
check "2l flow units: tool path real, tick, every 5 min, enabled (#1598)" '[ -s "$U/claude-flow.timer" ] && ! grep -q "%h/claude-setup" "$U/claude-flow.service" && grep -q "^ExecStart=.* -I .*/tools/flow-line tick$" "$U/claude-flow.service" && [ -f "$(sed -n "s/^ExecStart=.* -I \(.*flow-line\) tick$/\1/p" "$U/claude-flow.service")" ] && grep -q "^OnUnitActiveSec=5min$" "$U/claude-flow.timer" && grep -q "enable --now claude-flow.timer" "$T/sysctl.log"'
check "2m flow actions dir set and real (#1654)" 'X=$(sed -n "s/^Environment=FLOW_ACTIONS_DIR=//p" "$U/claude-flow.service"); [ -x "$X/merger-run-now" ] && [ -x "$X/run-flow-action.sh" ]'
out=$(sh "$I" undo 2>&1); rc=$?
check "8 undo exits 0" '[ $rc -eq 0 ]'
check "9 undo removes watchdog units and disables the timer" '[ ! -e "$U/office-watchdog.service" ] && [ ! -e "$U/office-watchdog.timer" ] && grep "disable --now" "$T/sysctl.log" | grep -q office-watchdog.timer'
check "9b undo disables the weekly note timer" 'grep "disable --now" "$T/sysctl.log" | grep -q weekly-process-note.timer'
check "9c undo disables the task-line timer" 'grep "disable --now" "$T/sysctl.log" | grep -q task-line-writer.timer'
check "9d undo disables the needs-you sweep timer" 'grep "disable --now" "$T/sysctl.log" | grep -q sweep-needs-you.timer'
check "9e undo disables the archive-done timer" 'grep "disable --now" "$T/sysctl.log" | grep -q archive-done-cards.timer'
check "9g undo disables and removes the ux-walk-trigger units" 'grep "disable --now" "$T/sysctl.log" | grep -q ux-walk-trigger.timer && [ ! -e "$U/ux-walk-trigger.service" ] && [ ! -e "$U/ux-walk-trigger.timer" ]'
check "9f undo disables the ux-walk timer" 'grep "disable --now" "$T/sysctl.log" | grep -q ux-walk.timer'
check "9h undo disables and removes the alarm-agent units" 'grep "disable --now" "$T/sysctl.log" | grep -q alarm-agent.timer && [ ! -e "$U/alarm-agent.service" ] && [ ! -e "$U/alarm-agent.timer" ]'
check "9i undo disables and removes the merge-sweep units (#1553)" 'grep "disable --now" "$T/sysctl.log" | grep -q claude-merge-sweep.timer && [ ! -e "$U/claude-merge-sweep.service" ] && [ ! -e "$U/claude-merge-sweep.timer" ]'
check "9i undo disables and removes the qa-notes units" 'grep "disable --now" "$T/sysctl.log" | grep -q qa-notes.timer && [ ! -e "$U/qa-notes.service" ] && [ ! -e "$U/qa-notes.timer" ]'
check "9k undo removes the gh-limit-alert units (#1582)" 'grep "disable --now" "$T/sysctl.log" | grep -q gh-limit-alert.timer && [ ! -e "$U/gh-limit-alert.service" ] && [ ! -e "$U/gh-limit-alert.timer" ]'
check "9j undo disables and removes the flow units (#1598)" 'grep "disable --now" "$T/sysctl.log" | grep -q claude-flow.timer && [ ! -e "$U/claude-flow.service" ] && [ ! -e "$U/claude-flow.timer" ]'
check "10 undo removes the others too" '[ -z "$(ls "$U")" ]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
