#!/bin/sh
# #535: every systemd .service under modules/ is audited for the
# PATH bug class (#525, #531): a script runs a tool that lives in
# ~/.local/bin (claude, gh) by bare name, and systemd's default
# user PATH lacks that directory.
#  NEEDS: must have the PATH line exactly once.
#  OK:    audited, does not need it (reason in the PR for #535).
# A new .service in neither list fails: audit it, then list it.
# Usage: sh modules/monitoring/health-checks/tests/test_unit_path_audit.sh
set -eu
R=${REPO_ROOT:-$(cd "$(dirname "$0")/../../../.." && pwd)}
WANT='Environment=PATH=%h/.local/bin:/usr/local/bin:/usr/bin:/bin'
NEEDS="claude/continuous-work/claude-wake claude/continuous-work/claude-work
claude/continuous-work/deploy-main claude/continuous-work/github-review
claude/continuous-work/secretary claude/continuous-work/ux-walk claude/continuous-work/ux-walk-trigger claude/continuous-work/weekly-process-note
claude/continuous-work/task-line-writer claude/continuous-work/sweep-needs-you
claude/continuous-work/queue-ask claude/continuous-work/claude-route-now
claude/continuous-work/claude-merge-sweep
claude/continuous-work/claude-flow
claude/continuous-work/archive-done-cards
claude/continuous-work/log-memory-hogs claude/continuous-work/ci-health claude/continuous-work/qa-notes claude/continuous-work/gh-limit-alert
claude/daily-reflection/daily-reflection claude/daily-reflection/label-issue-types claude/audit-manager-day/audit-manager-day
claude/major-digest/major-digest
claude/alarm-agent/alarm-agent claude/office-watchdog/office-watchdog claude/role-agents/watch-ci-failures review-agent/brief-manager-pr claude/role-agents/role-agent-ci
claude/role-agents/role-agent-planner claude/role-agents/finish-deploy-requests
monitoring/review-rcas/review-rcas monitoring/health-checks/run-health-checks
monitoring/heartbeat/send-heartbeat monitoring/heartbeat/check-app-from-other-host
monitoring/disk-monitor/check-disk-usage monitoring/cleanups/cleanups
monitoring/token-inventory/check-token-inventory
comms-app/snap-live-app comms-app/watch-verify system/dry-run-reminder system/manager-reminders
security/cloud-cert/check-cloud-cert-expiry"
OK="backup/config-snapshot/save-personal-configs
social-secretary/social-secretary-today
system/maintenance/clean-own-tmp
claude/install/claude-code-verify claude/usage/claude-usage-report
comms-app/comms-app comms-app/comms-app-dev comms-app/render-private-wiki comms-app/deadline-tick
monitoring/heartbeat/check-manager-session
monitoring/disk-monitor/clean-claude-scratch
monitoring/disk-monitor/prune-podman-images
monitoring/disk-monitor/snapshot-disk-fill
monitoring/leak-scan/scan-all-repos-for-leaks
monitoring/repo-fingerprints/check-repo-fingerprints
monitoring/security-digest/post-security-digest
monitoring/security-guard/run-security-guard
monitoring/security-guard/claude-guard-root-scan
monitoring/ssh-login-alert/copy-sshd-accepted
monitoring/ssh-login-alert/post-ssh-logins
monitoring/vpn-login-alert/post-vpn-logins
monitoring/vpn-login-alert/wg-handshakes-snapshot
network/private-ca/renew-server-cert
browsing/forward-browser-log
monitoring/cleanups/cleanups-failed clock/clock clock/clock-failed watchdog/watchdog watchdog/repair-run"
fails=0
for f in $(cd "$R/modules" && find . -name '*.service' | sed 's|^\./||;s|\.service$||' | sort); do
  file=$R/modules/$f.service
  n=$(grep -cxF "$WANT" "$file" || true)
  if echo "$NEEDS" | tr ' ' '\n' | grep -qxF "$f"; then
    if [ "$n" = 1 ]; then echo "ok   $f has PATH once"
    else echo "FAIL $f needs the PATH line once, has $n"; fails=$((fails+1)); fi
  elif echo "$OK" | tr ' ' '\n' | grep -qxF "$f"; then
    echo "ok   $f audited, no PATH needed"
  else
    echo "FAIL $f is not audited: add it to NEEDS or OK"; fails=$((fails+1))
  fi
done
for f in $(echo "$NEEDS $OK" | tr ' ' '\n'); do
  [ -f "$R/modules/$f.service" ] || { echo "FAIL listed but missing: $f"; fails=$((fails+1)); }
done
echo "failed $fails"
[ "$fails" = 0 ]
