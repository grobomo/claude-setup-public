# Organize by function: manifest draft (#1421)
<!-- Index: Organize by function: manifest draft || every tool, module and timer, #1421 -->

Draft only. Companion of [organize-by-function.md](organize-by-function.md). Proposed group for every file in tools/, every module, and every timer. Nothing here is enforced yet; phase 1 turns it into the real manifest.

Groups: temporal, resiliency, coding, organization, sharing, agent-management. Readings are in the plan.

## Tools (130)

| Tool | Group |
|---|---|
| README.md | organization |
| accept-merged-decisions | organization |
| after-deploy-allowlist.txt | coding |
| approval-queue | organization |
| approve-pr | coding |
| as-claude2 | agent-management |
| as-worker | agent-management |
| atomic_write.py | resiliency |
| audit-as-claude2 | agent-management |
| audit-manager-day | temporal |
| audit-manager-role | temporal |
| board | organization |
| board_repo.py | organization |
| build-merge-batch | coding |
| build-wiki-topics.py | organization |
| card_images.py | organization |
| carry-pr-ok | coding |
| check-comms-app-browser | sharing |
| check-file-modes | resiliency |
| check-flip-live-diff | coding |
| check-plan-phases | coding |
| check-plan-phases.py | coding |
| check-protected-paths | coding |
| check-queued-cards | organization |
| check-remote-worker-status | agent-management |
| check-test-env-leaks | coding |
| check-wiki-links.py | organization |
| check-wiki-numbers | organization |
| check-workflow-images | coding |
| ci-only-tests.txt | coding |
| cl | agent-management |
| claude-unattended | agent-management |
| collect-deploy-evidence | coding |
| cut-release | coding |
| deploy-main | coding |
| desk-quickfix | coding |
| dispatch-queued-cards | agent-management |
| doing | agent-management |
| draft-weekly-process-note | temporal |
| draw-shadow-redo | agent-management |
| dry-run-reminder | temporal |
| duty-ledger | organization |
| enable-pre-push-hook | coding |
| file-standing-card | temporal |
| file-ux-walk-card | temporal |
| find-ci-flake | coding |
| find-relevant-notes | organization |
| finish-deploy-requests | coding |
| flag_retry.py | resiliency |
| gh-limit-check | resiliency |
| gh_limit.py | resiliency |
| github-review-report | temporal |
| grade-worker-pr | coding |
| hand-merge-pr | coding |
| install-shellcheck | coding |
| link_paths.py | organization |
| lint-processes | organization |
| list-lessons | organization |
| list-wiki-review-pages.py | organization |
| live-desk-prompt.md | agent-management |
| log-memory-hogs | resiliency |
| log-server-change | organization |
| login-remote-worker | agent-management |
| major_digest_rules.py | temporal |
| measure-worker-busy | agent-management |
| merge_lock.py | coding |
| next-wiki-number | organization |
| plan_files.py | organization |
| post-major-digest | temporal |
| propose-add-worker | agent-management |
| read-card | organization |
| reap-worker-orphans | resiliency |
| reddit | agent-management |
| render-consent | sharing |
| report-admission-shadow | agent-management |
| report-ask-answers | organization |
| report-card-flow | organization |
| report-ci-health | coding |
| report-client-timeouts | resiliency |
| report-idle-minutes | agent-management |
| report-l1-dispatch | agent-management |
| report-no-cards-causes | organization |
| report-reflection-cost | agent-management |
| report-subagent-models | agent-management |
| report-worker-signals | agent-management |
| retarget-stacked-prs | coding |
| review-worker-pr | coding |
| route-act | organization |
| route-cards-to-workers | agent-management |
| route-merge-green-prs | coding |
| route-prs | agent-management |
| route-start | agent-management |
| route-stop | agent-management |
| route_admission.py | agent-management |
| run-after-deploy | coding |
| run-capped | resiliency |
| run-deep-review | coding |
| run-deep-review-agent | coding |
| run-live-checks | coding |
| run-local-tests | coding |
| run-mutation | coding |
| run-quickstart-blocks | coding |
| run-release-audit | coding |
| run-worker-exam | agent-management |
| save-worker-wip | resiliency |
| save-worker-wip-run | resiliency |
| scan-allowlist.txt | resiliency |
| scan-for-private-data.py | resiliency |
| secretary | sharing |
| select-ci-jobs | coding |
| self-merge-pr | coding |
| set-issue-priority | organization |
| setup-worker-account | agent-management |
| shellcheck-all-shell-files | coding |
| shellcheck-ci | coding |
| sketch-draw | sharing |
| snap-live-app | sharing |
| steps-to-pending | organization |
| stop-all-claude | resiliency |
| summarize-cpu-load | resiliency |
| swap-live-tree | coding |
| sync-worker-rules | agent-management |
| unblock-cards | organization |
| usage-pace | agent-management |
| watch-verify | temporal |
| worker-alarm | agent-management |
| worker_card.py | organization |
| write-browser-tar-env | sharing |
| write-gsu-install-plan | organization |
| write-qa-notes | temporal |

Directories in tools/: `gh-shim` resiliency (rate-limit wrapper), `local-tests.d` coding (test registry, one `.conf` each, group of the test it names), `__pycache__` ignored (not tracked).

## Modules

| Module | Group |
|---|---|
| modules/agent-firewall | agent-management |
| modules/backup | resiliency |
| modules/browsing | sharing |
| modules/comms-app | sharing |
| modules/console-runner | agent-management |
| modules/essence-tests | agent-management |
| modules/hardening | resiliency |
| modules/l1-support | agent-management |
| modules/monitoring | resiliency |
| modules/network | resiliency |
| modules/remote-workers | agent-management |
| modules/review-agent | coding |
| modules/security | resiliency |
| modules/social-secretary | sharing |
| modules/system | resiliency |
| modules/video-frames | sharing |
| modules/vps-builder | resiliency |
| modules/wiki-viewer | sharing |

Sub-modules that differ from their parent (or have none):

| Sub-module | Group |
|---|---|
| modules/claude/alarm-agent | agent-management |
| modules/claude/audit-manager-day | temporal |
| modules/claude/claude-user | agent-management |
| modules/claude/continuous-work | split (see timers) |
| modules/claude/daily-reflection | temporal |
| modules/claude/gsu-run | resiliency |
| modules/claude/hide-pr-attribution | coding |
| modules/claude/install | agent-management |
| modules/claude/lock | agent-management |
| modules/claude/major-digest | temporal |
| modules/claude/office-watchdog | resiliency |
| modules/claude/research | agent-management |
| modules/claude/role-agents | split (see timers) |
| modules/claude/second-claude-user | agent-management |
| modules/claude/subagent-models | agent-management |
| modules/claude/sudo-window | resiliency |
| modules/claude/usage | agent-management |
| modules/monitoring/review-rcas | organization |
| modules/monitoring/scheduled-jobs | temporal |
| modules/system/dry-run-reminder | temporal |

Other claude sub-modules not listed inherit nothing: phase 1 lists every directory under modules/claude, modules/monitoring, modules/hardening, modules/system, modules/backup, modules/network, modules/security with its own group (the check demands it). Their draft group is the parent's, except as above.

## Timers (54)

A timer takes the group of the job it starts, not a group of its own.

| Timer | Group |
|---|---|
| backup/config-snapshot/save-personal-configs.timer | resiliency |
| browsing/forward-browser-log.timer | sharing |
| claude/alarm-agent/alarm-agent.timer | agent-management |
| claude/audit-manager-day/audit-manager-day.timer | temporal |
| claude/continuous-work/archive-done-cards.timer | organization |
| claude/continuous-work/ci-health.timer | coding |
| claude/continuous-work/claude-wake.timer | agent-management |
| claude/continuous-work/claude-work.timer | agent-management |
| claude/continuous-work/deploy-main.timer | coding |
| claude/continuous-work/github-review.timer | temporal |
| claude/continuous-work/log-memory-hogs.timer | resiliency |
| claude/continuous-work/queue-ask.timer | agent-management |
| claude/continuous-work/secretary.timer | sharing |
| claude/continuous-work/sweep-needs-you.timer | organization |
| claude/continuous-work/task-line-writer.timer | agent-management |
| claude/continuous-work/ux-walk-trigger.timer | temporal |
| claude/continuous-work/ux-walk.timer | temporal |
| claude/continuous-work/weekly-process-note.timer | temporal |
| claude/daily-reflection/daily-reflection.timer | temporal |
| claude/daily-reflection/label-issue-types.timer | organization |
| claude/install/claude-code-verify.timer | agent-management |
| claude/major-digest/major-digest.timer | temporal |
| claude/office-watchdog/office-watchdog.timer | resiliency |
| claude/role-agents/finish-deploy-requests.timer | coding |
| claude/role-agents/role-agent-ci.timer | coding |
| claude/role-agents/role-agent-planner.timer | organization |
| claude/role-agents/watch-ci-failures.timer | coding |
| claude/usage/claude-usage-report.timer | agent-management |
| comms-app/render-private-wiki.timer | sharing |
| comms-app/snap-live-app.timer | sharing |
| comms-app/watch-verify.timer | temporal |
| monitoring/disk-monitor/check-disk-usage.timer | resiliency |
| monitoring/disk-monitor/clean-claude-scratch.timer | resiliency |
| monitoring/disk-monitor/prune-podman-images.timer | resiliency |
| monitoring/disk-monitor/snapshot-disk-fill.timer | resiliency |
| monitoring/health-checks/run-health-checks.timer | resiliency |
| monitoring/heartbeat/check-manager-session.timer | resiliency |
| monitoring/heartbeat/send-heartbeat.timer | resiliency |
| monitoring/leak-scan/scan-all-repos-for-leaks.timer | resiliency |
| monitoring/repo-fingerprints/check-repo-fingerprints.timer | resiliency |
| monitoring/review-rcas/review-rcas.timer | organization |
| monitoring/security-digest/post-security-digest.timer | resiliency |
| monitoring/security-guard/claude-guard-root-scan.timer | resiliency |
| monitoring/security-guard/run-security-guard.timer | resiliency |
| monitoring/ssh-login-alert/copy-sshd-accepted.timer | resiliency |
| monitoring/ssh-login-alert/post-ssh-logins.timer | resiliency |
| monitoring/token-inventory/check-token-inventory.timer | resiliency |
| monitoring/vpn-login-alert/post-vpn-logins.timer | resiliency |
| monitoring/vpn-login-alert/wg-handshakes-snapshot.timer | resiliency |
| network/private-ca/renew-server-cert.timer | resiliency |
| review-agent/brief-manager-pr.timer | coding |
| social-secretary/social-secretary-today.timer | sharing |
| system/dry-run-reminder.timer | temporal |
| system/maintenance/clean-own-tmp.timer | resiliency |
