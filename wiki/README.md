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

Most pages are listed in the generated index `INDEX.md`. It is not committed, so it is not a link here (a link would be a 404 on GitHub, #1492): open INDEX.html in the wiki viewer, or build it with `python3 -I tools/build-wiki-index.py` (#1428). **To add a page, put one line near its top: `<!-- Index: TITLE || NOTE -->` (NOTE optional). Do not edit this README for it.** Only the hand-kept entries below stay here.

- [New lessons: one file each (#318)](lessons/README.md) -- list: `tools/list-lessons`
- [Consent page for assisted console setup, draft (#1204)](legal/assisted-setup-consent.md) -- generated from a template + profile (#1237)
- [Consent page template (#1237)](legal/assisted-setup-consent.template.md) -- fixed terms with $name blanks
- [Legal drafts: consent template and access profiles (#1237)](legal/README.md)
- [Processes: label runbooks, format and loader (#1242)](processes/README.md)
- [Root cause analyses: one page per bug](rca/README.md)
- [Release audit reports](releases/README.md) (one audit file per release, indexed as a whole)
- Server change log (private wiki: server-changelog.md) -- every change to the reference server, and whether the script covers it

Decisions

Names: older records and plans say "sudo window". Since [0030](decisions/0030-gsu-run-only.md) Claude never holds sudo; the same tool is called "gsu run" (#227). Those records stay as written (history).

Levels: before #267 "L1" meant the Sonnet support agent; it is L2 now (L1 receptionist, L3 workers, L4 manager; [glossary](glossary.md)). Older records keep "L1".

- [Decision records: template and Topics line](decisions/README.md)
- [0073: auto-scale workers by RAM (#636)](decisions/0073-auto-scale-workers.md) -- draft

Plans
- [maintenance module](../modules/system/maintenance/README.md)
- [enable-kernel-psi (PSI boot arg, #649)](../modules/system/maintenance/README.md)
- [disk: measure and cap logs (queue scripts, #721)](../modules/system/maintenance/README.md)
- [setup-earlyoom (OOM killer, #661)](../modules/system/maintenance/README.md)
- [leak-scan module](../modules/monitoring/leak-scan/README.md)
- [review-rcas module: weekly RCA review timer (#524)](../modules/monitoring/review-rcas/README.md)
- [disk-monitor module: disk cards at 70/80/90%, scratch and image cleanup (#720)](../modules/monitoring/disk-monitor/README.md)
- Triage of the first CIS scan (private wiki: plans/cis-scan-triage.md)
- [Alarm agent (#1180)](../modules/claude/alarm-agent/README.md) -- L2 triage of watchdog alarms into worker cards; dry run (log only)
- [ux-walker module README (#1044, #1050)](../modules/claude/role-agents/ux-walker/README.md) -- phase 1: facts.py page facts; phase 4: flows.py; phase 8: file-ux-cards.py, seen.json, dedup, labels
- [Live desk prompt and quick fixes (#1330)](plans/live-issue-desk.md) -- tools/live-desk-prompt.md and tools/desk-quickfix; phase 5 built

Research

How-to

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
- [Lesson 1347: podman run under systemd needs --log-driver=none](lessons/1347-podman-stderr-journal-err.md)
