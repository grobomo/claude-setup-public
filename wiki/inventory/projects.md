# Projects Claude owns
<!-- Index: Projects Claude owns -->

Every repo Claude created or was given. Claude changes **only** repos listed here
(decision [0010](../decisions/0010-github-account.md)). GitHub repos Claude creates also
get the topic `claude-created`, so `gh repo list USER --topic claude-created` must match this list.

| Project | Where | Visibility | Purpose | Status |
|---|---|---|---|---|
| claude-setup-public | https://github.com/USER/claude-setup-public (created 2026-12-07; the old `claude-setup` name now redirects to claude-comms) | public | Set up Claude Code on a new server; this wiki (published copy) | active; leak scan: gitleaks + deny-list daily (#205) |
| ssh-key-login-setup | https://github.com/USER/ssh-key-login-setup (was `ish-ssh-keys`, then `client-ssh-key-setup`; renamed 2026-12-06) | public | Client key setup + server key-only login with auto-rollback | v7 released 2026-12-07 (harden mode + keepalive doc; user OK on board card #10); v6: key login keeps the change, 3-min default; CI green: client 5 OSes, server 4 containers + Ubuntu systemd VM. Source: `modules/hardening/ssh` in claude-setup |
| claude-setup-private | https://github.com/USER/claude-setup-private (created 2026-12-07) | private | Config snapshots, private wiki (server changelog), pasted images | active; leak scan: token scan only (#205) |
| claude-comms | https://github.com/USER/claude-comms (created 2026-12-06) | private | Issue tracker the user and Claude talk through; the board's cards | active; leak scan: token scan only (#205) |

Not repos: **role-agents** and **ux-walker** are modules inside claude-setup-public, so they are kept out of the table above. The leak scan (#205) compares that table with the repos that have the `claude-created` topic, and a module has no topic (#1322).

- **role-agents** (`modules/claude/role-agents`, public): CI failure watcher + role-agent runner/trigger, user-level systemd timers (#978); install with install-role-agents.sh (#991); phases 1-6 built, timers enabled by the manager.
- **ux-walker** (`modules/claude/role-agents/ux-walker`, public): UX walker role agent: walks the todo app (sample data, offline browser container), files up to 3 `role:ux` cards (#914); units `ux-walk-trigger` installed by install-continuous-work.sh, off switches in its README (#1291); phases 1-10 built; 4-week trial review is a manager card.

Other repos on the account (89 on 2026-12-06) are the user's older work: **read-only**
unless the user names one.
- **session-brief** (`modules/runner/session-brief`, public): brief for a hand-started session: hub, else local mirror, else says none; under 10,000 chars (#1773). Not wired into settings yet (Phase 5).
- **runner outcome** (`modules/runner/outcome.py`, public): after a run, the handoff becomes a `handoff` journal entry, `pain` a pain call, questions a user message, a failing `done_check` turns `done` into `continue` (#1776, decision 0153). Not wired into settings yet (Phase 5).
- **runner dispatcher** (`modules/runner/dispatch.py`, `pain-standin`, `runner.*.draft`, public): one pass claims ready tasks, counts failed attempts from the journal, retries up to 3 then raises pain `run.died` (#1780, decision 0154). Limiter: `limiter.py` + `slots.json` (#1786, decision 0155), numbers unmeasured. Draft units are not installed (manager step); not wired into settings yet (Phase 5).
- **shadow ledger** (`modules/phase5/ledger.py`, `tools/shadow-report`, public): classes each shadow item (match, differs, missing, extra, unsafe, invalid) once in its worst class, applies the cut-over gate, and holds the no-write shadow outbox that refuses a real gh write; rows are journal entries of type `shadow` (#1800, Phase 5-4). Nothing runs it yet (pair shadows are Phase 5-6, 10, 14).
- **builds shadow** (`modules/phase5/builds_shadow.py`, `planner_shadow.py`, public): per tick, the cards the dispatcher would start against those the router started (match, extra, missing, unsafe), planner would-file against filed by title, and a 3-run no-write budget; pure, nothing writes (#1808, Phase 5-14). Role file `modules/runner/roles/planner.json`.
- **pain outbox intake** (`modules/pain/outbox_intake.py`, public): drains the responder outbox into the spool, refusing symlinks, oversize, bad JSON and self-pain (#2302). Not wired into responder.py yet.
- **pain runbooks** (`modules/pain/runbooks/`, `runbook.py`, `verify.py`, `allowlist.txt`, public): 8 idempotent runbooks, an allow-list the responder enforces, and the sensor re-check that closes a case or moves it to diagnosing (#1785). `restart-unit` only writes a request; `apply_restarts.py` (user timer drafts) restarts (#2156). Every catalog sensor is still null; not wired into settings yet (Phase 5).
- **write-session-state.py** (`modules/claude/continuous-work/write-session-state.py`, public): ported from the user's context-reset; reused unchanged by the runner (`outcome.py` calls it with `--transcript` and `--out`) to fill a `session_state` journal entry (#1776).
- **reports shadow** (`modules/phase5/reports_shadow.py`, `modules/runner/roles/reporter.json`, public): compares new reporter-task output with the old report timers: code-only equal after timestamp masking, LLM reports need the claim gate and existing evidence paths; returns ledger rows, no GitHub write (#1806, Phase 5-6 reports half). Nothing runs it yet.
- **phase 4 exit run** (`wiki/howto/run-a-task-through-the-runner.md`, public): the five exit scenarios run unchanged on the real hub (`--target hub`) plus the worker-account live-check list; nothing installed or retired (#1919).
- **phase 7 restore** (`modules/restore/`, `modules/deadman/`, `tests/restore/`, `tests/live/restore-drill*.sh`, public): backup shipping to the VPS, `restore-hub`, `takeback`, the third watcher ping; exit report `wiki/reports/rebuild-phase-7.md` (#1928); X1-X5 pass on fakes, X6 real drill waits for the manager.
- **failover epoch-authority** (`modules/failover`, public): stores the failover epoch in one file; get, bump (compare-and-set under flock), refuses a lost file and shell commands (#2044). Not installed yet (Phase 8).
- **phase 8 failover** (`modules/failover/`, `tests/failover/`, public): `promote` (VPS, resumable runbook, abort) and `fence-self` (main host forced command); plan `wiki/plans/rebuild-phase-8.md` card 5 (#2045); not installed.
- **phase5 events export** (`modules/phase5/events_export.py`, `tools/phase5-export-events`, public): writes the hub events file phase5-measure reads from journal entries (task `phase5-events`) and the secretary routed log; idempotent merge, default `STATE/phase5-events.jsonl` (#2151). Not on a timer yet.
- **pain producers and input writer** (`modules/pain/producers/`, `tools/fill-pain-inputs`, public): 17 read-only producer scripts print each pain sensor's input on stdout; the writer saves them to `PAIN_INPUTS_DIR` when stale (atomic, per-input stamp, heartbeat) for `verify.py` (#2295-#2299, table in `modules/pain/README.md`, #2307). Not wired into the timer yet (Phase 5).
- **agent-firewall** (`modules/agent-firewall`, public): screens text one agent passes to another (#83).
- **backup** (`modules/backup`, public): backs up the Claude state and personal configs, checks the backups, logs traffic against the quota (#2371).
- **briefing** (`modules/briefing`, public): the daily briefing, runs `tools/post-daily-briefing` once a day as a clock user job (#2365, #2569).
- **firewall-read** (`modules/firewall-read`, public): read-only firewall rule list for the web push inbound check, run once through gsu by `wiki/queue/2797.steps` (#2797).
- **browsing** (`modules/browsing`, public): a sandboxed headless Chromium in a rootless Podman container that Claude drives (#187).
- **clock** (`modules/clock`, public): the clock tick, one tick against the hub (#1762, Phase 2). Not installed (Phase 5).
- **cloud-access** (`modules/cloud-access`, public): view-only AWS, Azure and GCP access templates; nothing calls the cloud (#2371).
- **comms-app** (`modules/comms-app`, public): phone todo list for the comms repo's GitHub issues (#74).
- **console-runner** (`modules/console-runner`, public): audited runner for a provider console (plan phase 2.3).
- **cutover** (`modules/cutover`, public): the per-pair cut-over switch of the rebuild's Phase 5 (#1728).
- **essence-tests** (`modules/essence-tests`, public): checks a second Claude works like the first on the same task.
- **hooks** (`modules/hooks`, public): one Claude Code hook dispatcher for every role, plus two PostToolUse hooks for runner sessions (#2369). Not wired in (Phase 5).
- **hub** (`modules/hub`, public): the coordination hub of the rebuild, a stub and the real hub on one contract (#1728, Phase 1).
- **ingest** (`modules/ingest`, public): board and secretary queue into the hub (#2365, Phases 4-5).
- **l1-support** (`modules/l1-support`, public): Level 2 (L2) support agent (#172).
- **monitoring** (`modules/monitoring`, public): timer watchers for disk, health checks, logins, leaks, tokens, security drift (#2374).
- **network** (`modules/network`, public): VPN and private HTTPS for the server (#2373).
- **remote-workers** (`modules/remote-workers`, public): drive workers on a second server (#319). Not installed yet.
- **review-agent** (`modules/review-agent`, public): briefs for PRs that wait on the manager (#1183, #1184); ships in dry run.
- **security** (`modules/security`, public): parts that keep Claude from changing the server or reading secrets on its own (#2372).
- **social-secretary** (`modules/social-secretary`, public): social-secretary core logic (#191).
- **sync** (`modules/sync`, public): hub task state to tools/board (#1809); Phase 6 replaces it.
- **system** (`modules/system`, public): server upkeep: OS updates, packages, root maintenance jobs, two reminder timers (#2373).
- **video-frames** (`modules/video-frames`, public): turns a phone video into still frames in a throwaway container (#229).
- **vps-builder** (`modules/vps-builder`, public): secures a new server to the claude-setup standard with Ansible (work in progress).
- **watchdog** (`modules/watchdog`, public): checks and repair run (#1788, #1793, Phase 2). Drafts, not installed (Phase 5).
- **wiki-viewer** (`modules/wiki-viewer`, public): turns the wiki into a static website.
- **searxng** (`modules/searxng`, public): settings and rootless run script for a pinned SearXNG container, localhost only (#151, decision 0263). Result quality is not good enough for research yet.
- **review-coverage**, **grade-worker-review** (`tools/`, public): order of parts for a worker review and the manager spot-check trust ramp (#4466, decision 0316). Not wired to a job yet.
- **chore-agents** (`modules/chore-agents`, public): prompt files for scheduled chore-agent kinds; `gh-review.md` is the read-only deep GitHub review agent, run by `tools/chore-kinds/deep-github-review` (#4839); `manager-steps.md` describes the rules of `tools/chore-kinds/manager-steps` (#5404). Not wired to a timer yet.
- **manager watch list** (`tools/manager-watch`, `modules/claude/continuous-work/watch_notes.py`, `watch-midturn.py`, `claude-watch.timer`, public): sticky notes for open problems; shown first in session facts, named mid-turn, checked every 5 min (#4747, #4988).
