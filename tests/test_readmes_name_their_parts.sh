#!/bin/bash
# #2407: one test for the "README names every part" shape (folds
# many tests/test_*readme*.sh, part of #1728). Each LIST line:
#   README <TAB> MODE <TAB> DIR [<TAB> MATCH]
# MODE says how the old test got the names:
#   top  entries of DIR on disk (dirs get a trailing /)
#   gtop git ls-files DIR, first path part (dirs get a trailing /)
#   gall git ls-files DIR, full path below DIR
#   gallc like gall, but rcas.d/NNNN.json is one name, rcas.d/
#         (#4480: one file per RCA, one bullet for them all)
#   gbase git ls-files DIR, file name only (any depth)
#   jobs  (#2567) no bullets: for each NAME.json in git ls-files
#         DIR, the job NAME must exist and its line 2 must start
#         "# Clock user job (#" and say something after "): ".
#         So a new job never edits the shared README.
# Each name must be in the head of a bullet line: the text of a
# line starting "- " up to its first colon, as `NAME` in backticks.
# So a dropped bullet, or a name moved into the prose after the
# colon, fails. MATCH "any" (#2427, folded per-module tests) is
# looser: `NAME` anywhere, then a backtick, a space (args) or
# the line end; a dropped bullet still fails.
# ROOT overrides the repo root (mutation tests); ONLY=README
# checks just that README's lines (small fixtures, #2567).
LIST='
modules/backup/README.md	top	modules/backup
modules/cloud-access/README.md	top	modules/cloud-access
modules/claude/README.md	top	modules/claude
modules/claude/alarm-agent/README.md	gtop	modules/claude/alarm-agent
modules/claude/audit-manager-day/README.md	gtop	modules/claude/audit-manager-day
modules/claude/claude-user/README.md	gtop	modules/claude/claude-user
modules/claude/daily-reflection/README.md	gtop	modules/claude/daily-reflection
modules/claude/hide-pr-attribution/README.md	top	modules/claude/hide-pr-attribution
modules/claude/major-digest/README.md	top	modules/claude/major-digest
modules/claude/manager-hand-work-guard/README.md	gtop	modules/claude/manager-hand-work-guard
modules/claude/office-watchdog/README.md	top	modules/claude/office-watchdog
modules/claude/install/README.md	top	modules/claude/install
modules/claude/weekly-report/README.md	top	modules/claude/weekly-report
modules/hardening/README.md	gtop	modules/hardening
modules/security/README.md	gtop	modules/security
modules/security/cloud-cert/README.md	top	modules/security/cloud-cert
modules/security/totp/README.md	top	modules/security/totp
modules/ingest/README.md	gtop	modules/ingest
modules/briefing/README.md	gbase	modules/briefing
modules/hooks/README.md	gall	modules/hooks
modules/network/README.md	top	modules/network
modules/network/private-ca/README.md	top	modules/network/private-ca
modules/network/wireguard/README.md	top	modules/network/wireguard
modules/system/README.md	top	modules/system
modules/system/maintenance/README.md	top	modules/system/maintenance
modules/system/updates/README.md	top	modules/system/updates
modules/runner/README.md	top	modules/runner
modules/sync/README.md	top	modules/sync
modules/watchdog/README.md	top	modules/watchdog
modules/wiki-viewer/README.md	top	modules/wiki-viewer
modules/video-frames/README.md	top	modules/video-frames
.github/README.md	gbase	.github
scripts/README.md	gall	scripts
config/README.md	gall	config
.githooks/README.md	gall	.githooks
modules/failover/README.md	top	modules/failover
modules/review-agent/README.md	top	modules/review-agent
modules/pain/README.md	gallc	modules/pain
modules/browsing/allow-lists/README.md	gbase	modules/browsing/allow-lists
modules/agent-firewall/README.md	top	modules/agent-firewall
modules/hooks/lib/README.md	top	modules/hooks/lib
modules/agent-firewall/hooks/README.md	top	modules/agent-firewall/hooks
modules/firewall-read/README.md	gbase	modules/firewall-read
modules/system/packages/README.md	top	modules/system/packages
modules/l1-support/README.md	top	modules/l1-support
modules/cutover/README.md	gtop	modules/cutover	any
modules/deadman/README.md	gtop	modules/deadman	any
modules/deadman/github/README.md	gtop	modules/deadman/github	any
modules/essence-tests/README.md	gall	modules/essence-tests	any
modules/restore/README.md	gall	modules/restore	any
modules/network/README.md	gbase	modules/network	any
modules/cloud-access/README.md	gbase	modules/cloud-access	any
modules/phase5/README.md	gbase	modules/phase5	any
modules/remote-workers/README.md	gtop	modules/remote-workers	any
modules/remote-workers/README.md	gbase	modules/remote-workers/tests	any
modules/console-runner/README.md	gtop	modules/console-runner	any
modules/console-runner/README.md	gbase	modules/console-runner/tests	any
modules/social-secretary/README.md	gtop	modules/social-secretary	any
modules/browsing/README.md	gtop	modules/browsing	any
modules/hub/contract/README.md	gbase	modules/hub/contract	any
modules/hub/migrations/README.md	gbase	modules/hub/migrations	any
modules/hub/stub/README.md	gbase	modules/hub/stub	any
modules/restore/units/README.md	top	modules/restore/units	any
modules/claude/continuous-work/stop-rules/README.md	top	modules/claude/continuous-work/stop-rules	any
modules/claude/continuous-work/flow-actions/README.md	top	modules/claude/continuous-work/flow-actions	any
modules/claude/role-agents/roles/README.md	top	modules/claude/role-agents/roles	any
modules/monitoring/security-guard/activity-rules/README.md	top	modules/monitoring/security-guard/activity-rules	any
modules/monitoring/security-guard/README.md	top	modules/monitoring/security-guard
modules/monitoring/ssh-login-alert/README.md	top	modules/monitoring/ssh-login-alert
modules/monitoring/cleanups/README.md	top	modules/monitoring/cleanups
modules/monitoring/disk-monitor/README.md	top	modules/monitoring/disk-monitor
modules/monitoring/janitor/README.md	top	modules/monitoring/janitor
modules/monitoring/master-log-part-silent/README.md	top	modules/monitoring/master-log-part-silent
modules/monitoring/health-checks/README.md	top	modules/monitoring/health-checks
modules/monitoring/heartbeat/README.md	top	modules/monitoring/heartbeat
modules/monitoring/leak-scan/README.md	top	modules/monitoring/leak-scan
modules/monitoring/repo-fingerprints/README.md	top	modules/monitoring/repo-fingerprints
modules/monitoring/review-rcas/README.md	top	modules/monitoring/review-rcas
modules/monitoring/scheduled-jobs/README.md	top	modules/monitoring/scheduled-jobs
modules/monitoring/security-checks/README.md	top	modules/monitoring/security-checks
modules/monitoring/sysadmin-scan/README.md	gtop	modules/monitoring/sysadmin-scan
modules/monitoring/security-digest/README.md	top	modules/monitoring/security-digest
modules/monitoring/token-inventory/README.md	top	modules/monitoring/token-inventory
modules/monitoring/vpn-login-alert/README.md	top	modules/monitoring/vpn-login-alert
modules/claude/gsu-run/shell/README.md	top	modules/claude/gsu-run/shell	any
modules/claude/lock/bashrc.d/README.md	top	modules/claude/lock/bashrc.d	any
modules/claude/research/skills/README.md	top	modules/claude/research/skills	any
modules/watchdog/checks.d/README.md	top	modules/watchdog/checks.d	any
modules/backup/config-snapshot/README.md	top	modules/backup/config-snapshot
modules/backup/restic/README.md	gtop	modules/backup/restic
modules/clock/clock.service.d/README.md	gtop	modules/clock/clock.service.d
modules/clock/jobs.d/README.md	gtop	modules/clock/jobs.d
modules/clock/user-jobs.d/README.md	jobs	modules/clock/user-jobs.d
modules/clock/user-jobs-fast.d/README.md	jobs	modules/clock/user-jobs-fast.d
modules/cloud-access/azure/README.md	gtop	modules/cloud-access/azure
modules/cloud-access/gcp/README.md	gtop	modules/cloud-access/gcp
modules/hardening/logging/README.md	gtop	modules/hardening/logging
modules/hardening/firewall/README.md	gtop	modules/hardening/firewall
modules/hardening/openscap/README.md	gtop	modules/hardening/openscap
modules/hardening/selinux/README.md	gtop	modules/hardening/selinux
modules/hardening/ssh/README.md	gtop	modules/hardening/ssh
modules/pain/producers/README.md	gtop	modules/pain/producers
modules/runner/roles/README.md	gtop	modules/runner/roles
modules/pain/runbooks/README.md	gtop	modules/pain/runbooks
modules/pain/sensors/README.md	gtop	modules/pain/sensors
modules/pain/scorer/README.md	gtop	modules/pain/scorer
modules/pain/heldout/README.md	gtop	modules/pain/heldout
'
D=${ROOT:-$(cd "$(dirname "$0")/.." && pwd)}
names() { # MODE DIR
  case $1 in
    top) for p in "$D/$2"/*; do
           n=${p##*/}; case $n in __pycache__|README.md) continue;; esac
           [ -d "$p" ] && n=$n/; echo "$n"; done ;;
    gtop) git -C "$D" ls-files "$2" | sed "s|^$2/||" |
           awk -F/ '{print (NF>1)?$1"/":$1}' | sort -u ;;
    gbase) git -C "$D" ls-files "$2" | sed 's|.*/||' ;;
    gall) git -C "$D" ls-files "$2" | sed "s|^$2/||" ;;
    gallc) git -C "$D" ls-files "$2" | sed -e "s|^$2/||" -e 's|^rcas\.d/.*|rcas.d/|' | sort -u ;;
  esac | grep -vxF README.md | grep -v '__pycache__'
}
fail=0 total=0
while IFS=$'\t' read -r R mode dir match; do
  [ -n "$R" ] || continue
  [ -z "$ONLY" ] || [ "$R" = "$ONLY" ] || continue
  [ -f "$D/$R" ] || { echo "FAIL: no $R"; fail=1; continue; }
  n=0
  if [ "$mode" = jobs ]; then
    while IFS= read -r j; do
      n=$((n+1)); job=$D/${j%.json}
      [ -f "$job" ] || { echo "FAIL: $j has no job ${j%.json}"; fail=1; continue; }
      sed -n 2p "$job" | grep -q '^# Clock user job (#[^)]*): ..*' ||
        { echo "FAIL: ${j%.json}: line 2 is not '# Clock user job (#N): what it does'"; fail=1; }
    done < <(git -C "$D" ls-files "$dir" | grep '\.json$')
    [ $n -gt 0 ] || { echo "FAIL: $R: no jobs found"; fail=1; }
    total=$((total+n)); continue
  fi
  while IFS= read -r name; do
    n=$((n+1))
    if [ "$match" = any ]; then
      awk -v want="\`$name" '{l=$0; while((i=index(l,want))){c=substr(l,i+length(want),1); if(c=="`"||c==" "||c=="")f=1; l=substr(l,i+1)}} END{exit !f}' \
        "$D/$R" || { echo "FAIL: $R does not name \`$name\`"; fail=1; }
    else
      awk -v want="\`$name\`" '/^- /{h=$0; sub(/:.*/,"",h); if(index(h,want))f=1} END{exit !f}' \
        "$D/$R" || { echo "FAIL: $R has no bullet head naming \`$name\`"; fail=1; }
    fi
  done < <(names "$mode" "$dir")
  [ $n -gt 0 ] || { echo "FAIL: $R: no names found"; fail=1; }
  total=$((total+n))
done <<< "$LIST"
[ $fail = 0 ] && echo "ok: all READMEs name each of $total names"
exit $fail
