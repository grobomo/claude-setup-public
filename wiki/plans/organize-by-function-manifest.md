# Organize by function: manifest draft (#1421)
<!-- Index: Organize by function: manifest draft || every tool, module and timer, #1421 -->

Draft only. Companion of [organize-by-function.md](organize-by-function.md). Proposed group for every file in tools/, every module, and every timer. Nothing here is enforced yet; phase 1 turns it into the real manifest.

Groups: temporal, resiliency, coding, organization, sharing, agent-management. Readings are in the plan.

## Tools (130)

**agent-management** (30)

- as-claude2
- as-worker
- audit-as-claude2
- check-remote-worker-status
- cl
- claude-unattended
- dispatch-queued-cards
- doing
- draw-shadow-redo
- live-desk-prompt.md
- login-remote-worker
- measure-worker-busy
- propose-add-worker
- reddit
- report-admission-shadow
- report-idle-minutes
- report-l1-dispatch
- report-reflection-cost
- report-subagent-models
- report-worker-signals
- route-cards-to-workers
- route-prs
- route-start
- route-stop
- route_admission.py
- run-worker-exam
- setup-worker-account
- sync-worker-rules
- usage-pace
- worker-alarm

**coding** (39)

- after-deploy-allowlist.txt
- approve-pr
- build-merge-batch
- carry-pr-ok
- check-flip-live-diff
- check-plan-phases
- check-plan-phases.py
- check-protected-paths
- check-test-env-leaks
- check-workflow-images
- ci-only-tests.txt
- collect-deploy-evidence
- cut-release
- deploy-main
- desk-quickfix
- enable-pre-push-hook
- find-ci-flake
- finish-deploy-requests
- grade-worker-pr
- hand-merge-pr
- install-shellcheck
- merge_lock.py
- report-ci-health
- retarget-stacked-prs
- review-worker-pr
- route-merge-green-prs
- run-after-deploy
- run-deep-review
- run-deep-review-agent
- run-live-checks
- run-local-tests
- run-mutation
- run-quickstart-blocks
- run-release-audit
- select-ci-jobs
- self-merge-pr
- shellcheck-all-shell-files
- shellcheck-ci
- swap-live-tree

**organization** (29)

- README.md
- accept-merged-decisions
- approval-queue
- board
- board_repo.py
- build-wiki-topics.py
- card_images.py
- check-queued-cards
- check-wiki-links.py
- check-wiki-numbers
- duty-ledger
- find-relevant-notes
- link_paths.py
- lint-processes
- list-lessons
- list-wiki-review-pages.py
- log-server-change
- next-wiki-number
- plan_files.py
- read-card
- report-ask-answers
- report-card-flow
- report-no-cards-causes
- route-act
- set-issue-priority
- steps-to-pending
- unblock-cards
- worker_card.py
- write-gsu-install-plan

**resiliency** (15)

- atomic_write.py
- check-file-modes
- flag_retry.py
- gh-limit-check
- gh_limit.py
- log-memory-hogs
- reap-worker-orphans
- report-client-timeouts
- run-capped
- save-worker-wip
- save-worker-wip-run
- scan-allowlist.txt
- scan-for-private-data.py
- stop-all-claude
- summarize-cpu-load

**sharing** (6)

- check-comms-app-browser
- render-consent
- secretary
- sketch-draw
- snap-live-app
- write-browser-tar-env

**temporal** (11)

- audit-manager-day
- audit-manager-role
- draft-weekly-process-note
- dry-run-reminder
- file-standing-card
- file-ux-walk-card
- github-review-report
- major_digest_rules.py
- post-major-digest
- watch-verify
- write-qa-notes

Directories in tools/: `gh-shim` resiliency (rate-limit wrapper), `local-tests.d` coding (test registry, one `.conf` each, group of the test it names), `__pycache__` ignored (not tracked).

## Modules

**agent-management** (5)

- agent-firewall
- console-runner
- essence-tests
- l1-support
- remote-workers

**coding** (1)

- review-agent

**resiliency** (7)

- backup
- hardening
- monitoring
- network
- security
- system
- vps-builder

**sharing** (5)

- browsing
- comms-app
- social-secretary
- video-frames
- wiki-viewer

Sub-modules that differ from their parent (or have none):

**agent-management** (8)

- claude/alarm-agent
- claude/claude-user
- claude/install
- claude/lock
- claude/research
- claude/second-claude-user
- claude/subagent-models
- claude/usage

**coding** (1)

- claude/hide-pr-attribution

**organization** (1)

- monitoring/review-rcas

**resiliency** (3)

- claude/gsu-run
- claude/office-watchdog
- claude/sudo-window

**split (see timers)** (2)

- claude/continuous-work
- claude/role-agents

**temporal** (5)

- claude/audit-manager-day
- claude/daily-reflection
- claude/major-digest
- monitoring/scheduled-jobs
- system/dry-run-reminder

Other claude sub-modules not listed inherit nothing: phase 1 lists every directory under modules/claude, modules/monitoring, modules/hardening, modules/system, modules/backup, modules/network, modules/security with its own group (the check demands it). Their draft group is the parent's, except as above.

## Timers (54)

A timer takes the group of the job it starts, not a group of its own. Names are the unit file names (unique); module and sub-module names are relative to modules/

**agent-management** (7)

- alarm-agent.timer
- claude-wake.timer
- claude-work.timer
- queue-ask.timer
- task-line-writer.timer
- claude-code-verify.timer
- claude-usage-report.timer

**coding** (6)

- ci-health.timer
- deploy-main.timer
- finish-deploy-requests.timer
- role-agent-ci.timer
- watch-ci-failures.timer
- brief-manager-pr.timer

**organization** (5)

- archive-done-cards.timer
- sweep-needs-you.timer
- label-issue-types.timer
- role-agent-planner.timer
- review-rcas.timer

**resiliency** (22)

- save-personal-configs.timer
- log-memory-hogs.timer
- office-watchdog.timer
- check-disk-usage.timer
- clean-claude-scratch.timer
- prune-podman-images.timer
- snapshot-disk-fill.timer
- run-health-checks.timer
- check-manager-session.timer
- send-heartbeat.timer
- scan-all-repos-for-leaks.timer
- check-repo-fingerprints.timer
- post-security-digest.timer
- claude-guard-root-scan.timer
- run-security-guard.timer
- copy-sshd-accepted.timer
- post-ssh-logins.timer
- check-token-inventory.timer
- post-vpn-logins.timer
- wg-handshakes-snapshot.timer
- renew-server-cert.timer
- clean-own-tmp.timer

**sharing** (5)

- forward-browser-log.timer
- secretary.timer
- render-private-wiki.timer
- snap-live-app.timer
- social-secretary-today.timer

**temporal** (9)

- audit-manager-day.timer
- github-review.timer
- ux-walk-trigger.timer
- ux-walk.timer
- weekly-process-note.timer
- daily-reflection.timer
- major-digest.timer
- watch-verify.timer
- dry-run-reminder.timer

