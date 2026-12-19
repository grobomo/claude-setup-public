# claude-setup knowledge base

Notes from setting up Claude Code on a fresh server, written so we (and others) can
understand later *what* we did and *why*.

**Issue numbers** like `#8` or "card #46" refer to the author's PRIVATE
repo (claude-comms; see [howto/three-repos.md](howto/three-repos.md)), not to
this repo's issues. They mark where a discussion happened; the reasoning
itself is in the decision records and plans.

## At a glance

How the setup works today, in five points:
- **Phone first:** the user works from a phone; Claude runs
  unattended on a small VPS and talks through GitHub issues
  ([0001](decisions/0001-github-issues-workflow.md)).
- **Private access:** WireGuard VPN for the phone
  ([0031](decisions/0031-wireguard-phone-vpn.md)).
- **Three repos:** public setup, private setup, private comms
  ([0026](decisions/0026-three-repos-public-private-comms.md)).
- **Secretary:** one queue hands issue comments to Claude one
  at a time ([0022](decisions/0022-secretary-replaces-issue-workers.md)).
- **gsu:** Claude never holds sudo; root steps run from an
  approved plan ([0027](decisions/0027-gsu-runs-approved-steps.md),
  [0030](decisions/0030-gsu-run-only.md)).

## Sections

- `decisions/` -- Decision records (template: [decisions/README.md](decisions/README.md)). One file per decision: context, options, choice, why.
  Never edit an old decision to change it; write a new one that supersedes it.
- `plans/` -- Plans for scripts and features, written before building them. Rules: [plans/README.md](plans/README.md)
- `howto/` -- Short, task-focused guides.
- `legal/` -- Customer-facing terms and consent drafts (not legal advice; need a lawyer).
- `rca/` -- Root cause analysis per bug fix (tools/ship, which checked it, is retired: 0056).
- `lessons.md` -- Training manual: reusable patterns and gotchas.
- `lessons/` -- New lessons, one file each (no shared append point).
- `topics.map` -- Topics for old records (read-only). New records carry a `Topics: a b` line; `tools/build-wiki-topics.py` builds `wiki/topics/` (not committed) on demand (#1255).
- `inventory/` -- What we own (projects) and what we trust (dependencies).
- `research/` -- What others do, with sources (community opinion labeled).
- `reviews/` -- Plan vs outcome reviews.

## Index

- [Lessons (training manual)](lessons.md)
- [New lessons: one file each (#318)](lessons/README.md) -- list: `tools/list-lessons`
- [How to read the flow line (#1594)](howto/flow-line.md) -- flow.jsonl, facts line, alarms
- [Worker notes: corrections from review (#275)](worker-notes.md) -- workers read it first
- [UX principles for apps (read before building any UI)](ux-principles.md)
- [UX walk of the todo app at phone width, 2026-12-17 (#950)](ux-walks/2026-12-17-todo-app.md)
- [Consent page for assisted console setup, draft (#1204)](legal/assisted-setup-consent.md) -- generated from a template + profile (#1237)
- [Legal drafts: consent template and access profiles (#1237)](legal/README.md)
- [Consent page template (#1237)](legal/assisted-setup-consent.template.md) -- fixed terms with $name blanks
- [Processes: label runbooks, format and loader (#1242)](processes/README.md)
- [Process: deploy v1, runbook for deploy cards (#1244)](processes/deploy.md)
- [Alarm runbook: owner and first action per alarm (#1172)](howto/alarm-runbook.md)
- [Answer a worker flag in one step (#1532)](howto/answer-worker-flag.md)
- [VPS idempotence check](howto/vps-idempotence-ci.md) - apply the playbook twice, fail on change (#1274)
- [Read-only GCP access by X.509 federation, owner steps (#1362)](howto/gcp-read-only-access.md)
- [AWS read-only access via Roles Anywhere: owner steps (#1360)](howto/aws-read-only-access.md)
- [Read a card with its reactions (#648)](howto/read-card.md)
- [Card spec "After:" line holds a card until done (#1336)](howto/card-after-line.md)
- [Dry-run rollouts: end date, pass rule, auto reminder (#1197)](howto/dry-run-rollouts.md)
- [The manager duty ledger: count hand duties, weekly view (#1134)](howto/manager-duty-ledger.md)
- [Evidence watch: verify a card when its condition happens (#825)](howto/watch-verify.md)
- [GitHub rate limits: backoff, shared cards copy, health check (#669)](howto/gh-rate-limit.md)
- [Read the router RAM admission log, shadow mode (#660)](howto/router-admission-shadow.md)
- [Prod/dev split, phase 3a (#1435)](plans/prod-dev-split.md) -- state table, live-tree consumers, PROD_URL for the checks
- [Batch merge train (#1342)](plans/batch-merge-train.md) -- one CI run for several approved PRs; phase 0 (#1357) cuts sweep refreshes first
- [Backlog of one-time worker jobs (#995)](plans/backlog.md) -- `tools/file-standing-card` files the top unfiled entry (P4) when no standing job is due
- [Standing work for idle workers (#953)](plans/standing-work.md) -- the list `tools/file-standing-card` files from
- [Refill the worker queue automatically (#976)](plans/auto-refill-queue.md) -- standing gate fix, backlog, alarm, planner agent, idle metric
- [Lesson 1065: bound the exception to a cap too](lessons/1065-bound-every-retry-path.md)
- [Lesson 966: stale-while-revalidate for the issue cache](lessons/966-stale-while-revalidate.md)
- [Lesson 1563: every tool that runs update-branch shares the one refresh slot](lessons/1563-one-refresh-slot-for-all-mergers.md)
- [Lesson 1012: nowrap keeps a flex title on one line](lessons/1012-flex-title-nowrap.md)
- [Lesson 1566: a test suite gets its own long timeout, and the text names the limit](lessons/1566-live-check-timeout.md)
- [Lesson 1107: keep the old folder as a symlink for user units](lessons/1107-symlink-old-folder-for-units.md)
- [Lesson 808: do not compare a count to a count of a different population](lessons/808-count-vs-other-population.md)
- [Lesson 842: a shared read needs a TTL longer than the gap](lessons/842-share-read-needs-ttl-longer-than-gap.md)
- [Router asks for another worker account (#662)](howto/propose-add-worker.md)
- [Reap worker processes orphaned by timed-out Bash calls (#810)](howto/reap-worker-orphans.md)
- [UX check inventory (checks run on the live app by tools/snap-live-app, #647)](ux-check-inventory.md)
- [Add a worker to the board Agent field (#665)](howto/add-agent-option.md)
- [Glossary: names and levels L1-L4](glossary.md)
- [TODO: moved to the project board](todo.md)
- [Ideas and future projects](ideas.md)
- [Report: why workers sit in no-cards (#935)](reports/no-cards-causes.md)
- [Report: essence transfer tests, step 5 (#1029)](reports/essence-transfer-report.md)
- [Root cause analyses: one page per bug](rca/README.md)
- [RCA 0001: secretary since mark stuck](rca/0001-secretary-since-mark-stuck.md)
- [RCA 0002: log roles passed an empty CA path](rca/0002-log-role-ca-cert-empty.md)
- [RCA 0003: one reply posted twice](rca/0003-relay-double-post.md)
- [RCA 0004: log e2e fails only on the CI runner](rca/0004-e2e-apparmor-rsyslog.md)
- [RCA 0005: ship pushed a tree it never checked](rca/0005-ship-push-race.md)
- [RCA 0006: todo list showed Verify and Parked as Backlog](rca/0006-list-verify-parked-as-backlog.md)
- [RCA 0007: status line and Now card named different issues](rca/0007-status-line-now-card-drift.md)
- [RCA 0008: a // comment cut chat.js short](rca/0008-chat-js-comment-cut-code.md)
- [RCA 0009: compaction ate the restart handoff](rca/0009-handoff-archived-on-compact.md)
- [RCA 0010: secretary calls died "database is locked"](rca/0010-secretary-db-locked.md)
- [RCA 0011: `done --react` was posted as reply text](rca/0011-done-react-posted-as-text.md)
- [RCA 0012: browser checks showed one failure per ship](rca/0012-screenshot-check-one-failure-per-ship.md)
- [RCA 0013: long replies cut or lost](rca/0013-long-reply-cut.md) (#207)
- [RCA 0014: Now column still drifted from the status line](rca/0014-now-column-four-writers.md) (#219)
- [RCA 0015: VPS2 stopped receiving logs after step 4](rca/0015-log-receiver-wiped-by-sender.md) (#68)
- [RCA 0016: "[claude] reply" posted as a real comment](rca/0016-placeholder-reply-posted.md) (#235)
- [RCA 0017: closing note hid the answer buttons](rca/0017-closing-note-hid-ask.md) (#177)
- [RCA 0018: router stopped, PR list too big for one argument](rca/0018-route-prs-argv-too-long.md)
- [RCA 0019: main CI red after merging PR 43 (push-only workflow)](rca/0019-push-only-workflow-broke-main.md)
- [RCA 0020: router crashed on an empty usage percent](rca/0020-router-crash-empty-limit.md)
- [RCA 0021: workers idle for hours at 91% weekly usage](rca/0021-workers-idle-usage-cap.md)
- [RCA 0022: manager task line named a card not in Now](rca/0022-manager-off-now-card.md)
- [RCA 0023: auto-review blind to a body-only fix (#635)](rca/0023-auto-review-body-only-fix.md)
- [RCA 0024: status blocks vanish or float away from Now cards](rca/0024-status-blocks-vanish.md)
- [RCA 0025: user screenshots were never opened by anyone](rca/0025-screenshots-never-read.md)
- [RCA 0026: daily reflection refused (bare code fence)](rca/0026-reflection-refused-bare-fence.md)
- [RCA 0027: refused auto-review left a PR stuck](rca/0027-refused-review-stuck-pr.md)
- [RCA 0028: stop-all did not save a remote worker's work](rca/0028-remote-work-not-saved-on-stop.md)
- [RCA 0029: worker PR open 9.6 h, scorecard limit 4 h (#1063)](rca/0029-worker-pr-open-9h.md)
- [RCA 0030: worker PR 1015 open 8 h, stale approval not alerted (#1367)](rca/0030-pr-1015-protected-head-moved.md)
- [Projects Claude owns](inventory/projects.md)
- [Release audit reports](releases/README.md) (one audit file per release, indexed as a whole)
- [Dependencies: trusted components, hashes, vulnerability checks](inventory/dependencies.md)
- [Installed copies: repo files copied by installers, and how each re-syncs (#893)](inventory/installed-copies.md)
- Server change log (private wiki: server-changelog.md) -- every change to the reference server, and whether the script covers it
- [Log a server change (changelog repo, one file per row)](howto/log-server-changes.md) (#294)
- [Apply queued fleet requests with one run](howto/apply-pending-approvals.md) (#453)
- [gsu approval queue: one plan for all cards](howto/approval-queue-gsu.md) (#454)
- [Log in a remote worker (VPS2)](howto/login-remote-worker.md) (#468; stop/resume step, #631), [gsu plan for claude5](howto/gsu-login-vps2-claude5.plan.md)
- [Approval queue: one yes for many cards](howto/approval-queue.md) (#459)

Decisions

Names: older records and plans say "sudo window". Since [0030](decisions/0030-gsu-run-only.md) Claude never holds sudo; the same tool is called "gsu run" (#227). Those records stay as written (history).

Levels: before #267 "L1" meant the Sonnet support agent; it is L2 now (L1 receptionist, L3 workers, L4 manager; [glossary](glossary.md)). Older records keep "L1".

- [0001 Work from GitHub issues, unattended](decisions/0001-github-issues-workflow.md)
- [0002 A script installs the prerequisites](decisions/0002-prereqs-script.md)
- [0003 Install man pages](decisions/0003-install-man-pages.md)
- [0004 Claude gets its own GitHub account](decisions/0004-bot-github-account.md) (superseded by 0010)
- [0005 The wiki lives inside each project repo](decisions/0005-wiki-inside-each-project.md)
- [0006 Backup and disaster recovery](decisions/0006-backup-and-disaster-recovery.md) (proposed)
- [0007 Security review: reddit-reader](decisions/0007-review-reddit-reader.md)
- [0008 SSH: keys only, no root login](decisions/0008-ssh-keys-only.md)
- [0009 Hardening baseline: OpenSCAP CIS profile](decisions/0009-hardening-baseline.md) (proposed)
- [0010 Claude uses the user's account USER](decisions/0010-github-account.md)
- [0011 Mark Claude's GitHub comments; never respond to them](decisions/0011-mark-claude-comments.md)
- [0012 An idle interactive Claude gives way to unattended work](decisions/0012-idle-interactive-session.md)
- [0013 Passwordless sudo for a few fixed scripts (proposed)](decisions/0013-narrow-sudo-for-fixed-scripts.md)
- [0014 SELinux rollout choices](decisions/0014-selinux-rollout-choices.md)
- [0015 Security logging: persistent journal + audit rules](decisions/0015-security-logging.md)
- [0016 sshd hardening: second drop-in, keep crypto policy](decisions/0016-sshd-hardening-dropin.md)
- [0017 Todo board: GitHub Projects, issues are the cards](decisions/0017-todo-board-github-projects.md)
- [0018 EPEL via AlmaLinux x86_64_v2 rebuild, pinned to minor](decisions/0018-epel-almalinux-altarch.md)
- [0019 Firewall: public zone allows ssh only](decisions/0019-firewall-public-zone-ssh-only.md)
- [0103 Firewall tool: firewalld, one small script](decisions/0103-firewall-tool-firewalld.md)
- [0104 Disk monitor reads the system journal](decisions/0104-disk-monitor-reads-system-journal.md)
- [0105 Major updates: digest, Major level, outage push](decisions/0105-major-updates-digest.md)
- [0106 Cloud credentials: certificate, short sessions, read-only first](decisions/0106-cloud-credentials-cert-short-sessions.md)
- [0107 Office watchdog escalation on](decisions/0107-watchdog-escalation-on.md)
- [0108 Workers never wait on manager review](decisions/0108-workers-never-wait-on-review.md)
- [0109 Provider console access for assisted setup](decisions/0109-provider-console-access.md)
- [0110 Every P0 stops all workers](decisions/0110-every-p0-stops-all-workers.md)
- [0126 A worker in p0-standby rebases its conflicting PRs](decisions/0126-p0-standby-rebases.md)
- [0130 A worker in p0-standby also runs its send-back fixes](decisions/0130-p0-standby-fixes-send-backs.md)
- [0131 Protected OK carry](decisions/0131-protected-ok-carry.md): the Manager: OK review survives clean main-merges
- [0135 REFRESH_CAP default 0: disjoint PRs merge on green (#1583)](decisions/0135-refresh-cap-zero.md)
- [0133 Protected paths in two tiers](decisions/0133-protected-path-tiers.md): process tools merge via the sweep with the review gate forced to block (#1552) -- proposed
- [0128 The P0 split cap is a rolling window, not a lifetime count](decisions/0128-p0-split-rolling-cap.md)
- [0129 The batch draft survives a disjoint main move while its CI runs](decisions/0129-batch-keeps-draft-while-ci-pending-and-main-disjoint.md)
- [0111 TOTP code at the gsu terminal, no push yet](decisions/0111-totp-code-at-gsu-terminal.md)
- [0112 Consent page = template + access profiles (#1237)](decisions/0112-consent-template-and-profiles.md)
- [0113 Auto-recall: borrow the design, build (#1260)](decisions/0113-auto-recall-borrow-design-and-build.md)
- [0114 Serial merge train; OK carries over a pure update (#1287)](decisions/0114-serial-merge-train.md)
- [0115 Trunk plus fast-forward-only prod branch; semver releases with audit (#1293)](decisions/0115-prod-branch-and-releases.md)
- [0116 Cloud certs: offline CA, 90-day leafs (#1261)](decisions/0116-cloud-leaf-certs-offline-ca.md)
- [0117 Live issue desk: own short-lived session (#1320)](decisions/0117-live-desk-own-session.md)
- [0118 Cloud credential tools: sources, pins, token facts (#1261)](decisions/0118-cloud-cli-sources.md)
- [0119 Carry a Manager OK by patch-id (#1334)](decisions/0119-carry-ok-by-patch-id.md)
- [0120 CI pulls debian and alpine from a ghcr.io mirror, pinned by digest (#1369)](decisions/0120-ci-images-from-ghcr-mirror.md) -- proposed
- [0127 Refresh slot: after 2 refreshes, merge when main moved only in other files (#1523)](decisions/0127-refresh-cap-merge-on-disjoint.md)
- [0121 CI runs once per change; stale runs cancel (#1329)](decisions/0121-ci-no-duplicate-push-runs.md)
- [0125 Batch merge train replaces the serial step (#1455)](decisions/0125-batch-merge-train.md)
- [0123 The manager delegates work; it does not do it (#1395)](decisions/0123-manager-delegates-not-does.md)
- [0122 prod moves only after the tap; rollback is a forced push inside the tap (#1451)](decisions/0122-rollback-force-push-after-tap.md)
- [Decision records: template and Topics line](decisions/README.md)
- [0020 sudo window: sudo itself enforces the end time](decisions/0020-sudo-window-notafter-expiry.md) (old name; now "gsu run", see 0030)
- [0021 gitleaks in CI for secret patterns (proposed)](decisions/0021-gitleaks-in-ci.md)
- [0022 Secretary replaces per-issue workers](decisions/0022-secretary-replaces-issue-workers.md) -- supersedes 0001
- [0023 Secretary stays a module of this repo](decisions/0023-secretary-stays-in-this-repo.md) (#6)
- [0024 Claude gets its own Unix user; window = plan commands](decisions/0024-claude-own-unix-user.md) (#8)
- [0025 Two repos: public setup + private claude-comms](decisions/0025-two-repos-public-and-claude-comms.md) (#64) -- superseded by 0026
- [0026 Three repos: setup public, setup private, comms](decisions/0026-three-repos-public-private-comms.md) (#64)
- [0027: gsu runs approved plan steps (sudo window v4)](decisions/0027-gsu-runs-approved-steps.md) (old name; now "gsu run", see 0030)
- [0028: Claude posts as its own GitHub machine account](decisions/0028-machine-account-for-claude.md)
- [0029: Ansible (distro packages only) for the VPS builder](decisions/0029-ansible-for-vps-builder.md)
- [0030: gsu-run only: Claude never holds sudo](decisions/0030-gsu-run-only.md)
- [0031: WireGuard for private phone access](decisions/0031-wireguard-phone-vpn.md)
- [0032: Server state and open gaps go in a private wiki](decisions/0032-private-wiki-pages.md)
- [0033: Agent firewall; quarantined Reddit unattended](decisions/0033-agent-firewall.md)
- [0034: Playwright screenshots in CI only](decisions/0034-playwright-screenshots-in-ci.md)
- [0035: dnsmasq for the VPN friendly name](decisions/0035-dnsmasq-vpn-name.md)
- [0036: compact context at 120k tokens](decisions/0036-compact-window-120k.md)
- [0037: fleet admin key in CI, no from=](decisions/0037-fleet-key-in-ci-any-source.md)
- [0038: every bug fix needs a root cause analysis](decisions/0038-rca-for-bug-fixes.md)
- [0039: sshd LoginGraceTime 30 -> 60](decisions/0039-ssh-login-grace-60.md)
- [0040: claude may run as claude2, logged](decisions/0040-claude-as-claude2-logged.md)
- [0041: one Queued column (Inbox + Next)](decisions/0041-queued-column.md)
- [0042: claude2 works in a clone, sends PRs; Agent field on the board](decisions/0042-claude2-work-tracking.md)
- [0043: Browser packages (#187)](decisions/0043-browser-packages.md) -- superseded by 0044
- [0044: Browser container as built (#187)](decisions/0044-browser-container-built.md) -- accepted
- [0045: The user presses the final Buy button (#187)](decisions/0045-user-presses-buy.md) -- accepted
- [0046: Private CA root key is made on the phone (#183)](decisions/0046-root-key-on-phone.md) -- accepted
- [0047: Video frames: RPM Fusion ffmpeg in a container (#229)](decisions/0047-video-frames-container.md) -- accepted
- [0048: L1 dispatches worker cards, I check afterwards (#264)](decisions/0048-l1-dispatches-worker-cards.md) -- accepted (L1 = now L2)
- [0049: tap a link for Open / Summarize / Copy (#220)](decisions/0049-link-tap-menu.md) -- accepted
- [0050: workers plan their own cards (#275)](decisions/0050-workers-plan-their-own-cards.md) -- accepted, supersedes the 0048 start gate
- [0051: worker alarm reads the router heartbeat (#275)](decisions/0051-alarm-reads-router-heartbeat.md) -- accepted, changes the idle-alarm plan
- [0052 Workers have full control](decisions/0052-workers-have-full-control.md) -- accepted
- [0053 Protected paths: one list, a local check](decisions/0053-protected-paths-local-check.md) -- accepted
- [0054 Manager-session alarm runs on the server (#304)](decisions/0054-manager-alarm-on-server.md) -- accepted
- [0055 Sell setup plus training; no hosting (#235)](decisions/0055-sell-setup-plus-training.md) -- proposed
- [0057 gsu per worker: one run, one account, one lock (#291)](decisions/0057-gsu-per-worker.md) -- proposed
- [0059 Protect main with a ruleset: no delete, no force push (#354)](decisions/0059-protect-main-ruleset.md) -- accepted
- [0060 Copy only sshd Accepted lines for the login alert (#370)](decisions/0060-sshd-accepted-copy.md) -- proposed
- [0062 Install remote workers with a vps-builder role (#319)](decisions/0062-remote-workers-role.md) -- accepted
- [0063 Pending approval status, one approval for many (#459)](decisions/0063-pending-approval-status.md) -- accepted
- [0066 One gated job for the deploy batch (#453)](decisions/0066-one-gated-job-for-the-deploy-batch.md)
- [0068 Manager merges protected-path PRs; gate is gsu (#450)](decisions/0068-manager-merges-protected-prs.md) -- accepted
- [0069 "Needs decision" is the manager's; "Needs approval" the user's (#559)](decisions/0069-needs-decision-vs-needs-approval.md) -- accepted
- [0070: Accept reflection proposals #579, #580](decisions/0070-accept-reflection-579-580.md)
- [0071: Reddit for workers goes through a broker in the router (#567)](decisions/0071-reddit-broker-for-workers.md) -- accepted
- [0072: router has no usage cap (use 100% of quota, #612)](decisions/0072-router-no-usage-cap.md) -- accepted
- [0073: auto-scale workers by RAM (#636)](decisions/0073-auto-scale-workers.md) -- admission gate + earlyoom
- [0074: rule 6 review of earlyoom (#661)](decisions/0074-review-earlyoom.md) -- proposed
- [0073: auto-scale workers by RAM (#636)](decisions/0073-auto-scale-workers.md) -- draft
- [0075: live-app screenshots and a UX check inventory (#647)](decisions/0075-live-app-ux-snapshots.md)
- [0076: shared browser image tar in /var/tmp (#693)](decisions/0076-shared-browser-tar-in-var-tmp.md)
- [0077: keep admission in shadow until the estimate is fixed (#660)](decisions/0077-hold-admission-enable.md)
- [0078: Playwright WebKit repro deferred (#741)](decisions/0078-webkit-repro-deferred.md)
- [0079: stop sudo's syslog copy for workers (#753)](decisions/0079-sudo-no-syslog-for-workers.md)
- [0080: sudo I/O logs kept 90 days, then deleted (#754)](decisions/0080-sudo-io-log-retention.md) -- proposed
- [0081: the merge step flips "manager accepts on merge" records (#765)](decisions/0081-flip-decisions-on-merge.md)
- [0082: the app attaches PDF and text files, not only pictures (#774)](decisions/0082-attach-pdf-and-text-files.md) -- proposed
- [0083: pace the manager by the weekly usage limit: ok, lean, triage (#783)](decisions/0083-weekly-usage-pacing.md) -- proposed
- [0084: archive Done cards older than 2 days (#802)](decisions/0084-archive-done-cards.md) -- proposed
- [0085: admission count cap follows the worker roster (#815, #816)](decisions/0085-admission-cap-follows-roster.md) -- accepted
- [0086: evidence watch for conditions the user cannot catch by hand (#825)](decisions/0086-evidence-watch.md) -- proposed
- [0087: every Queued card goes to workers unless labeled manager (#830)](decisions/0087-route-all-cards-unless-manager.md) -- proposed
- [0088: claude6 on VPS2, two workers and a crash-recovery test (#831)](decisions/0088-vps2-two-workers-crash-test.md) -- proposed
- [0090: swap-in holds a start only with a PSI stall (#945)](decisions/0090-swapin-needs-psi-stall.md) -- proposed
- [0092: standing work for starved workers (#953)](decisions/0092-standing-work-for-starved-workers.md) -- proposed
- [0093: red means danger only (#969)](decisions/0093-red-means-danger-only.md) -- accepted
- [0089: CI pulls base images from quay.io and ECR Public, not Docker Hub (#866)](decisions/0089-ci-images-off-docker-hub.md) -- proposed
- [0091: Worker PRs merge on green CI (#948)](decisions/0091-merge-on-green-ci.md) -- accepted
- [0094: Now cards leave after a 30-minute grace period (#968)](decisions/0094-now-grace-period.md) -- proposed
- [0095: Remove tools that nothing calls (#1023)](decisions/0095-remove-dead-tools.md) -- proposed
- [0096: Bound the extra fix runs past MAX_FIXES (#1065)](decisions/0096-bound-extra-fix-runs.md) -- accepted
- [0097: Open plans need a Phases list (#976)](decisions/0097-plans-need-phases-list.md) -- accepted
- [0098: Local browser check adopts CI font (#1033)](decisions/0098-local-browser-check-adopts-ci-font.md) -- accepted
- [0099: Planner refills on starvation](decisions/0099-planner-refills-on-starvation.md) -- accepted
- [0100: CPU load follows sessions](decisions/0100-cpu-load-scales-with-sessions.md) -- accepted
- [0101: workers run at low effort by default](decisions/0101-workers-run-at-low-effort.md) -- accepted (#1104)
- [0102: pre-push hook runs run-local-tests](decisions/0102-pre-push-hook-runs-local-tests.md) -- accepted
- [0067 App-pages check: browser and page target (#534)](decisions/0067-app-pages-browser-and-target.md)
- [0065 Local test map: one file per test (#489)](decisions/0065-local-tests-one-file-per-test.md) -- accepted, supersedes 0064
- [0064 Union merge for tools/local-tests.conf (#485)](decisions/0064-union-merge-local-tests-conf.md) -- superseded by 0065
- [0061 Run only the test-modules jobs a change needs (#256)](decisions/0061-per-job-ci-path-filters.md) -- accepted
- [0058 one shellcheck version: CI pinned to the server's EPEL release (#329)](decisions/0058-one-shellcheck-version.md)
- [0056 Retire tools/ship; PRs only (#287)](decisions/0056-retire-tools-ship.md) -- accepted

Plans
- [Setup scripts: fresh server -> working Claude](plans/setup-script.md)
- [Modular VPS builder: secure a new server to our standard](plans/vps-builder.md) -- draft, #68
- [Versions, prod and dev branch, release process](plans/versioning-and-releases.md) -- proposed, #1293
- [CI health loop: an agent watches CI and files fixes (#960)](plans/ci-health-loop.md)
- [Wiki viewer: browse the wiki like Wikipedia from the phone](plans/wiki-viewer.md) -- draft, #69
- [Multi-Claude: several Claudes on the same projects](plans/multi-claude.md) -- draft, #68
- [Essence transfer tests: does a second Claude work like me?](plans/essence-transfer-tests.md) -- draft, #68
- [gsu v6: watch, decision gates, cancel](plans/gsu-v6.md) -- draft, #70
- [Pending approval queue: manager decides, one gsu or deploy for all](plans/450-pending-approval-queue.md) -- accepted, #450
- [CI triggers on tools/local-tests.d/**](plans/492-ci-trigger-local-tests-d.md) -- applied, #492
- [Zero "Waiting on user", one gsu](plans/450-zero-waiting-one-gsu.md) -- active, #450
- [Needs decision vs Needs approval](plans/450-needs-decision-approval.md) -- active, #450, #559
- [Auto-scale workers to RAM: research and plan](plans/auto-scale-workers.md) -- draft, #636
- [Watch gsu runs, offer a fix](plans/gsu-watch-and-fix.md) -- built, #97
- [Swipe review of gsu steps](plans/563-swipe-review.md) -- first part built, #563
- [Menu on each message (edit, delete)](plans/comms-message-menu.md) -- built, #102
- [Claude usage: see it, reduce it](plans/claude-usage.md) -- #72
- [Comms web app (phone todo list for issues)](plans/comms-web-app.md) -- #74
- [Lessons archive (lessons that no longer apply)](lessons-archive.md)
- [Module layout (draft)](plans/modules.md)
- [Install prerequisites script](plans/install-prereqs.md)
- [Backup and disaster recovery](plans/backup-and-recovery.md)
- [Turn SELinux on](plans/selinux.md)
- [Continuous work module](plans/continuous-work.md)
- [Fresh restarts, self-review, sudo windows](plans/self-management.md) (old name; now "gsu run", see 0030)
- [sshd hardening drop-in (0016)](plans/ssh-hardening-dropin.md)
- [one GitHub issue per sudo window](plans/sudo-window-github-record.md) (old name; now "gsu run", see 0030)
- [Stop hook rules judged by Haiku](plans/stop-hook-model-judge.md)
- [Root maintenance while Claude is stopped](plans/maintenance-while-claude-stopped.md)
- [Board keeps itself current](plans/board-automation.md)
- [maintenance module](../modules/system/maintenance/README.md)
- [enable-kernel-psi (PSI boot arg, #649)](../modules/system/maintenance/README.md)
- [disk: measure and cap logs (queue scripts, #721)](../modules/system/maintenance/README.md)
- [setup-earlyoom (OOM killer, #661)](../modules/system/maintenance/README.md)
- [leak-scan module](../modules/monitoring/leak-scan/README.md)
- [review-rcas module: weekly RCA review timer (#524)](../modules/monitoring/review-rcas/README.md)
- [disk-monitor module: disk cards at 70/80/90%, scratch and image cleanup (#720)](../modules/monitoring/disk-monitor/README.md)
- [Todo board sync (Trello)](plans/todo-board-sync.md)
- Triage of the first CIS scan (private wiki: plans/cis-scan-triage.md)
- [PII and secret scan before publishing](plans/pii-scan-ci.md)
- [Heartbeat + dead man's switch (#46)](plans/heartbeat.md)
- [Token inventory and expiry alerts (#99)](plans/token-inventory.md)
- [Log who reads token files (#99)](plans/token-read-audit.md)
- [App audit log: who did what (#177)](plans/app-audit-log.md)
- [Deploy to many VPSes safely (#68)](plans/fleet-deploy.md)
- [Log forwarding, rsyslog mutual TLS (#68)](plans/log-forwarding.md)
- [GitHub secretary queue (#56, draft)](plans/github-secretary.md)
- [Secretary: queue the user's stop-reactions (#105)](plans/secretary-reactions.md)
- [Secretary: Claude reacts to the user's comments (#195)](plans/claude-reactions.md)
- [Health checks from one manifest, staggered (#166)](plans/health-checks.md)
- [Claude Code install: verified, pinned](plans/claude-code-install.md) -- #40, method waits on user
- [Polite web reader](plans/polite-web-reader.md) -- robots.txt, delays, cache, stop on block (#43)
- [Secretary: several repos + 6-hourly review](plans/secretary-multi-repo-and-review.md)
- [Public copy + three-repo workflow](plans/public-repo.md) (#64)
- [Claude Code from the signed package repo](plans/claude-code-package-install.md)
- [Claude as its own Unix user (#8)](plans/claude-unix-user.md)
- [Moving Claude to its own user: steps + rollback (#8)](plans/claude-user-migration.md)
- [Sketch pad + receptionist chat (#80)](plans/receptionist.md)
- [Private repo becomes claude-comms (#64)](plans/comms-repo.md) -- superseded by three-repos.md
- [Three repos: setup public, setup private, comms (#64)](plans/three-repos.md) -- done, decision 0026
- [Logging next steps (#7)](plans/logging-next.md) -- approved: login alerts, digest, FSS, auditd group
- [Screen receptionist hand-overs (#80)](plans/receptionist-screen.md) -- step 1 building
- [Private wiki pages (#69 part 2)](plans/private-wiki-pages.md) -- done
- [Fresh session before idle (#78 step 4)](plans/fresh-session-before-idle.md) -- built
- [Agent firewall between agents (#83)](plans/agent-firewall.md) -- built
- [L1 support agent (#172)](plans/l1-support-agent.md) -- built (L1 = now L2)
- [Secure bulk VPN onboarding (#169)](plans/secure-bulk-vpn-onboarding.md) -- future plan
- [Receptionist relays updates (#80)](plans/receptionist-relay.md) -- built
- [VPN address + friendly name (#89)](plans/vpn-address-and-name.md) -- proposed
- [Board columns move by themselves (#87)](plans/board-auto-columns.md) -- Now = the item being worked on
- [Visual QA: phone screenshots (#92)](plans/visual-qa-screenshots.md) -- building
- [QA watch before Done (#83)](plans/qa-watch.md) -- Verify column, 48 h watch (#167)
- [Verify before close (#167)](plans/verify-before-close.md) -- never close early; auto-close after 48 h
- [Pictures in the todo app (#120)](plans/comms-app-pictures.md) -- shipped
- [Load earlier messages in the todo app (#124)](plans/comms-app-load-earlier.md) -- shipped
- [Picture thumbnails in the todo app (#125)](plans/comms-app-thumbnails.md) -- shipping
- [Live updates in the todo app (#126)](plans/comms-app-live-updates.md) -- building
- [Claude status line in the todo app (#132)](plans/claude-status-line.md) -- done (claude2 too)
- [Help button on every page (#142)](plans/help-button.md) -- building
- [Learn from answer-button picks (#123)](plans/ask-answer-analytics.md) -- shipped
- [Checking GitHub pages for the user (#121)](plans/check-github-pages.md) -- proposed
- [Priority from the Project field, default P3 (#134)](plans/priority-field.md) -- building
- [New issues at the top of Queued (#149)](plans/new-issue-top.md) -- building
- [Feedback picture (#143)](plans/feedback-screenshot.md) -- building
- [Measure the user's time managing work (#139)](plans/measure-user-management-time.md) -- building
- [One Queued column (#141)](plans/queued-column.md) -- live
- [claude2 does real work (#107)](plans/claude2-real-work.md) -- step 1: board agent done; doing + app next
- [Oversight of worker Claudes (#107)](plans/claude-oversight.md) -- gate, rule check, 1-in-20 redo, exam; span 3-4
- [Route cards to workers (#239)](plans/route-cards-to-workers.md) -- triage label worker-ok; secretary starts idle workers
- [More workers: claude3/4, manager role (#262)](plans/more-workers.md) -- 2 new worker users, max 2 running, I only review
- [Stop all button (#250)](plans/stop-all.md) -- one tap stops every Claude; Resume to restart
- [L1 does the repeated triage steps (#240)](plans/l1-auto-triage.md) -- (L1 = now L2) draft: priority, worker briefs, wiki-first answers
- [L1 dispatches cards to workers (#239, #264)](plans/l1-dispatch.md) -- (L1 = now L2) step 1 built: shared deny check, Brief in route-start
- [Security guard (#258)](plans/security-guard.md) -- config manifest, drift check, hash-chained log; flag only
- [2FA (TOTP) approval (#249)](plans/totp-approval.md) -- root-owned verifier, push, draft; part 1 built
- [Todo app second login step (#261)](plans/todo-app-login.md) -- TOTP login on the VPN, plan only, draft
- [Schedule calendar view (#237)](plans/schedule-calendar-view.md) -- zoom views 5 min to a year; v1 built (next + k*period); systemd-analyze next
- [Receptionist chat pictures (#243)](plans/receptionist-chat-pictures.md) -- paste pictures; Haiku reads them; linked on hand-over
- [Subagent model rules (#246)](plans/subagent-model-rules.md) -- task-to-model table, daily check
- [A WireGuard key per person (#169)](plans/wireguard-key-per-person.md) -- built, waiting on the key
- [SearXNG searches leave from home (#151)](plans/searxng-via-home.md) -- draft, waiting on answers
- [List refreshes when the new-issue box closes (#170)](plans/comms-app-refresh-on-close.md) -- live
- [List refreshes on any change, 5 s poll (#171)](plans/comms-app-faster-refresh.md) -- live
- [Back goes to the previous issue (#168)](plans/back-stack.md) -- live
- [Reactions show at once (#184)](plans/instant-reactions.md) -- live
- [New-issue box fits the screen (#176)](plans/new-issue-box-height.md) -- live
- [Sticky list header, search on scroll-up (#175)](plans/list-sticky-header.md) -- live
- [Comment box grows with the text (#179)](plans/bigger-comment-box.md) -- live
- [Secretary watches deploy runs (#180)](plans/secretary-watch-run.md) -- live
- [Text size slider, pinch-zoom blocked again (#182)](plans/text-size-slider.md) -- slider removed, pinch-zoom blocked (live)
- [Now group above pinned (#186)](plans/now-above-pinned.md) -- live
- [Author tags on issues and comments (#190)](plans/author-tags.md) -- live
- [Ship attempt counter and self-review (#188)](plans/ship-status.md) -- shipped with this change
- [Daily reflection on issues (#206)](plans/daily-reflection.md) -- built
- [Browser with your logins (#187)](plans/online-browsing.md) -- built; login view next
- [HTTPS via a private CA (#183)](plans/https-private-ca.md) -- agreed; root key on the phone (0046)
- [gsu-ask: answer sudo prompts on your screen (#107)](plans/gsu-ask.md) -- approved, needs a sudo install
- [VPN login alert, 1 min (#169)](plans/vpn-login-alert.md) -- built, needs a sudo install
- [Schedule view for all timers (#193)](plans/schedule-view.md) -- built (steps 1-3)
- [Social secretary (#191)](plans/social-secretary.md) -- accepted; parts 1-4 (core logic, phone page, timer, summary call API) built, see modules/social-secretary
- [One leak scan for all projects (#205)](plans/leak-scan-all-projects.md) -- building
- [One source of truth for Now (#219)](plans/one-now-source.md) -- done
- [Browser live view (#187)](plans/browser-live-view.md) -- done 2026-12-12
- [UI tokens: one style for all pages (#217)](plans/ui-tokens.md) -- proposed
- [Summarize a link on long press (#220)](plans/summarize-link.md) -- built (tap menu)
- [Rename levels to L1-L4 by model size (#267)](plans/level-rename.md) -- phase 1 built: words and marker; phase 2 (ids) later
- [Rename sudo window to gsu run (#227)](plans/gsu-run-rename.md) -- phase 1 and index note done; phase 2 waits for the user
- [Issue process alignment (#245)](plans/issue-process-alignment.md) -- proposed
- [Sell as a product (#235)](plans/sell-as-product.md) -- phase 0 decided (0055), phase 1 next
- [Updates feed with an account manager (#233)](plans/updates-feed.md) -- approved, building
- [Major updates digest, Major level, outage push (#1147)](plans/major-updates-digest.md) -- approved, building
- [Cloud credentials for AWS, Azure, GCP (#1158)](plans/cloud-credentials.md) -- planned
- [Auto-recall of lessons and decisions (#1147)](plans/auto-recall-notes.md) -- planned
- [Receptionist web lookup, quarantined (#117, #220)](plans/receptionist-web-lookup.md) -- approved, building
- [Worker idle alarm (#275)](plans/worker-idle-alarm.md) -- phase 1 built
- [Worker busy watch (#1395)](plans/worker-busy-watch.md) -- reviewed, phase 1-2 cards filed
- [Worker flow redesign (#1420)](plans/worker-flow-redesign.md) -- P0: fast router, remote end signal, batch merge, flow alarms
- [Worker autonomy (#275)](plans/worker-autonomy.md) -- built
- [Workers do all the work (#275)](plans/workers-do-all-work.md) -- reviewed, building
- [gsu per worker: design (#291)](plans/gsu-per-worker.md) -- design (step 5a), install steps (5c, #293)
- [Second-family plan reviewer (#259)](plans/second-family-reviewer.md) -- research done, waits on user
- [Two workers on VPS2 (#319)](plans/vps2-workers.md) -- live (claude5); follow-ups #623, #624, #626, #630
- [Office watchdog (#332)](plans/office-watchdog.md) -- reviewed; step 1 (dry-mode checker) built, [module](../modules/claude/office-watchdog/README.md)
- [Alarm agent (#1180)](../modules/claude/alarm-agent/README.md) -- L2 triage of watchdog alarms into worker cards; dry run (log only)
- [Sudo plan: install fixed audit (#279)](plans/279-sudo-audit-install-plan.md) -- written, not run
- [Disk under 70% (#719)](plans/disk-under-70.md) -- reviewed; monitor to a worker, root steps need gsu
- [Role agents with memory (#978)](plans/role-agents.md) -- draft; timer-run roles, wrapper-owned memory, CI role first
- [Alarm agent (#1172)](plans/alarm-agent.md) -- draft; L2 files alarm cards for L3, L4 reviews later
- [Review agent: briefs for PRs that wait on the manager (#1175)](plans/review-queue-agent.md) -- draft; inbox at the merge gate, read-only Sonnet brief, draft verdict, learns from manager verdicts
- [Deployment agent (#1209)](plans/deploy-agent.md) -- draft; L3 worker for dry-run verdicts, live-check triage, deploy follow-ups
- [Label-triggered processes (#1238)](plans/label-processes.md) -- accepted; a card label picks a runbook any worker follows; replaces the named deploy worker
- [Manager duties and running without the manager (#742)](plans/manager-duties.md) -- draft; duty list, target list, cards A-G
- [UX walker role agent (#1038)](plans/ux-walker.md) -- building (phases 1-4, 7, 9 built); walks the app at phone size, rule checks first, Haiku second, max 3 P4 cards per run
- [ux-walker module README (#1044, #1050)](../modules/claude/role-agents/ux-walker/README.md) -- phase 1: facts.py page facts; phase 4: flows.py; phase 8: file-ux-cards.py, seen.json, dedup, labels
- [Alarms get resolved (#1172)](plans/alarm-resolution.md) -- step 0 done (0107), step 3 done (runbook), steps 1-2 planned
- [P0 all-hands mode (#381)](plans/p0-all-hands.md) -- steps 1-5 built; supersedes Focus (#282)
- [New-customer deploy (#1201)](plans/new-customer-deploy.md) -- reviewed; track 1 customer docs + terms, track 2 assisted console with audit
- [Live issue desk (#1320)](plans/live-issue-desk.md) -- planned; a Claude answers at once while the user has the issue open
- [Live desk prompt and quick fixes (#1330)](plans/live-issue-desk.md) -- tools/live-desk-prompt.md and tools/desk-quickfix; phase 5 built

Research
- [How others run Claude from GitHub issues](research/2026-12-06-autonomous-issue-workers.md)
- [Logging to audit malicious activity](research/2026-12-06-security-logging.md)
- [Security guard research (#258)](research/2026-12-12-security-guard.md) -- reuse map, hook facts, similar projects
- [sshd hardening for a phone-only user](research/2026-12-06-ssh-hardening.md)
- [Free off-site storage for restic](research/2026-12-07-free-backup-storage.md)
- [BorgBase: operator, jurisdiction, risks](research/borgbase-provider-check.md) -- #11
- [Screening receptionist hand-overs](research/2026-12-08-receptionist-screen.md) -- #80
- [Two Claudes on shared work](research/2026-12-08-two-claudes.md) -- #68
- [Managing tokens: inventory and audit](research/2026-12-09-token-management.md) -- #99
- [Second-family reviewer (#259)](research/2026-12-13-second-family-reviewer.md) -- other-vendor review, privacy
- [Several Claudes on one server](research/2026-12-09-several-claudes-one-server.md) -- #107
- [How Claude Code works (docs only)](research/2026-12-11-how-claude-code-works.md) -- #52
- [Open-source agents vs Claude Code](research/2026-12-11-open-source-agents.md) -- #52

How-to
- [What are CIS, SCAP, and OpenSCAP?](howto/openscap-and-cis.md)
- [SSH disconnects, tmux, and resuming Claude](howto/ssh-disconnects-and-tmux.md)
- [Scrolling in Claude Code](howto/scrolling-claude-code.md)
- [The receptionist: limits and how to change it](howto/receptionist.md)
- [Create the normal admin user](howto/create-admin-user.md) -- useradd, wheel, sudo check (#39)
- [The 6-hourly GitHub review](howto/github-review.md)
- [Self-merge a worker PR](howto/self-merge-worker-prs.md) -- the four gates, exit codes, limits (#286)
- [Swap the live tree for a git clone](howto/swap-live-tree-to-git-clone.md) -- tools/swap-live-tree: clone, test, pause timers, swap, rollback (#288)
- [Run a mutation check safely](howto/run-mutation-checks.md) -- tools/run-mutation: mutate a temp copy, never the real tree (#519)
- [Run the comms-app browser check before you push](howto/check-comms-app-in-browser.md) -- tools/check-comms-app-browser: CI's Playwright check in the offline browser image (#670)
- [Pin the browser image tar for workers](howto/browser-tar-env.md) -- root-owned /etc pin file + gsu plan so the check may load the shared tar (#715)
- [After deploy: PR field (#1216)](howto/after-deploy-field.md) -- lines deploy-main runs after a merge: tests or listed scripts only
- [Deploy main to the live tree](howto/deploy-main-timer.md) -- tools/deploy-main: pull, health check, roll back (#289)
- [Draw a sketch, one shape at a time](howto/draw-a-sketch.md) -- tools/sketch-draw: add a shape, redraw all, look, repeat (#350)
- [The three repos: where things live](howto/three-repos.md) -- read first: setup public, setup private, comms
- [GitHub machine account for Claude](howto/set-up-claude-machine-account.md) -- phone pushes for Claude posts (#6)
- [QuickStart: join the VPN from your phone](howto/join-the-vpn-quickstart.md) -- for invited users, placeholders (#169)
- [Customer quickstart (#1203)](howto/customer-quickstart.md) -- set up Claude on your own server, step by step
- [Terms and risks (#1203)](legal/terms-and-risks.md) -- DRAFT, not legal advice; data flows, no warranty
- [Set up a new VPS](howto/set-up-new-vps.md) -- add Claude's key in 7 short lines, then the builder (#68)
- [Deploy to many VPSes safely](howto/deploy-to-many-vpses.md) -- approve-gated workflow, canary then batches (#68)
- [How the GitHub secretary works](howto/how-the-secretary-works.md) -- #73
- [The "what is Claude doing" line](howto/status-line.md) -- task line via tools/doing + automatic step line (#132)
- [Review a worker Claude's PR](howto/review-worker-prs.md) -- rubric for me and tools/review-worker-pr (#239)
- [Protect the guard paths](howto/protect-guard-paths.md) -- CODEOWNERS list, the self-merge check, the branch rule (#285)
- [Use P0 all-hands mode](howto/use-p0-all-hands.md) -- pick a card, all workers switch, end it (#381)
- [Run a P0 (manager guide)](howto/run-a-p0.md) -- grace, stop, split, standby, end; what the manager does (#570)
- [Prune always-loaded rules](howto/prune-always-loaded-rules.md) -- audit, sizes before/after, proposals (#260)

## Writing rules

- Cite a source for every fact: official docs URL, man page, or command output (with the command).
- Date every check ("checked 2026-12-05"). Tools change.
- Mark anything unverified as **UNVERIFIED** until it is checked.
- ASCII only, no emojis. Concise.
- **This wiki will be published.** No passwords, tokens, IP addresses, hostnames, or personal details.
  Use placeholders like `<server>` and `$USER`.

## Reference environment

AlmaLinux 10.2, Claude Code 2.1.337, dnf 4.20.0 (checked 2026-12-05).
Hardware (checked 2026-12-06 with `nproc`, `free -h`, `df -h /`, `/proc/cpuinfo`):
1 vCPU, 451 MiB RAM, 512 MiB swap, 29 GB disk. KVM guest **without** nested virtualization
(no `vmx`/`svm` CPU flags, no `/dev/kvm`), so it cannot run VMs. An interactive Claude Code
session uses about 326 MB of RAM.

## Reviews
- [2026-12-06 night review](reviews/2026-12-06-night.md)
- [2026-12-09 gsu security audit (#106)](reviews/2026-12-09-gsu-security-audit.md)
- [2026-12-15 gsu batch audit (#106)](reviews/2026-12-15-gsu-batch-audit.md)
