# Research: Linux admin and agent-monitoring tips vs the security guard (#4704)
<!-- Index: Linux admin and agent-monitoring tips vs the guard || gap table and card ideas (#4704, part of #4413) -->

Question (user, #4413): "Check Reddit for Linux admin tips and agent monitoring tips too". Scope: research only; the guard is not changed here.

## What could and could not be checked
- Reddit: workers have no direct Reddit access. The source was the router's Reddit summaries posted on PR #4206: the quarantined reader (output wrapped as untrusted-data and screened), which is the tool the card requires. All three queries were answered there (r/selfhosted, r/linuxadmin, r/sysadmin), but only the r/selfhosted summary (three threads) is folded into this page, see "Reddit (community opinion)". It had no sandbox or egress content. The r/linuxadmin and r/sysadmin summaries are not yet used here (see "Not done").
- Stack Exchange (Server Fault, Unix and Linux): NOT found. Two searches returned vendor docs, blogs and mailing lists, no SE thread. Gap, say so.
- What follows is web-search material (vendor docs, vendor blogs, a mailing list): NOT community opinion. Counts below are recurrence across the few independent pages seen, weak evidence. Search snippets only; no page was read in full and no repo was opened.

## Sources (one line each)
- S1 Red Hat RHEL 8 Auditing the system: docs.redhat.com/en/documentation/red_hat_enterprise_linux/8/html/security_hardening/auditing-the-system_security-hardening (per-user trail by UID; broad rules cost performance).
- S2 Elastic Security Labs, Linux detection engineering with auditd: elastic.co/security-labs/blog/linux-detection-engineering-with-auditd (rules per host, config management).
- S3 haxrob, process name stomping: haxrob.net/process-name-stomping/ (ps shows a name the process can rewrite).
- S4 SANS ISC diary on process masquerading: isc.sans.edu/forums/diary/861/ (compare name with /proc/PID/exe).
- S5 Elastic prebuilt rule, prctl name stomping: elastic.co/guide/en/security/current/potential-process-name-stomping-with-prctl.html (auditd rule on prctl).
- S6 linux-audit mailing list: listman.redhat.com/archives/linux-audit/2008-August/005481.html (log clone and execve).
- S7 Claude Code sandboxing docs: code.claude.com/docs/en/sandboxing (sandbox is one layer; fails open unless sandbox.failIfUnavailable).
- S8 Agent SDK secure deployment: code.claude.com/docs/en/agent-sdk/secure-deployment (proxy allowlist can be bypassed by domain fronting; block egress except the proxy).
- S9 Hardening checklists (SANS, CIS pointers, dev.to guides): sans.org/media/score/checklists/LinuxCheatsheet.pdf (AIDE baseline kept off-server, review auditd reports with aureport, fail2ban, SSH, SELinux).
- S10 Agent observability posts: dev.to/dombinic/your-ai-agents-are-failing-silently-heres-how-to-catch-it-3gca; dzone.com/articles/tool-call-observability-reliable-secure-ai-agents (log blocked attempts too; tool-call sequence anomalies).

## Tip -> guard table
Guard paths are under modules/monitoring/security-guard/.

Each tip has an id (T1-T15). The short table fits a phone (38 columns); the legend below it has the long text.

| Id  | Seen in  | Status  |
|-----|----------|---------|
| T1  | S1 S2 S9 | have    |
| T2  | S9       | have    |
| T3  | S9       | partial |
| T4  | S1       | have    |
| T5  | S3 S4    | gap     |
| T6  | S1 S5 S6 | gap     |
| T7  | S5       | gap     |
| T8  | S10      | partial |
| T9  | S10      | gap-low |
| T10 | S7       | gap     |
| T11 | S8       | partial |
| T12 | S9       | have    |
| T13 | S9       | have    |
| T14 | S9       | partial |
| T15 | S2       | have    |

Legend (tip; guard file; note):
- T1: watch sudoers, sshd, gsu dir with auditd; claude-guard.rules:3-7.
- T2: hash-chain / off-host baseline; check-security-drift.py:219-234.
- T3: file integrity baseline (AIDE-like); manifest.json (16 entries); config only, not /usr/bin or /etc broadly.
- T4: list processes by account; check-agent-processes.
- T5: ps name can be faked, check /proc/PID/exe; none (decision 0307 names it).
- T6: log execve, not just ps snapshots; claude-guard.rules has file watches only.
- T7: alert on prctl name change; none.
- T8: log blocked tool attempts too; activity-rules/*.json read transcripts; unknown if denied calls are read.
- T9: tool-call sequence anomaly; rules are fixed patterns.
- T10: sandbox must fail closed; manifest claude-settings hash; no check that sandbox.failIfUnavailable is set.
- T11: egress allowlist, block direct; firewall-zones entries; no check of agent egress.
- T12: listening ports baseline; manifest.json:72.
- T13: review auditd reports (aureport); root-scan reads ausearch -k; one key only.
- T14: fail2ban, SSH hardening; sshd -T hash in root scan; no failed-login count.
- T15: rules rolled out per host by config mgmt; install-security-guard.sh.

## Gap cards worth building
1. Exe check in check-agent-processes: for each listed process read /proc/PID/exe and flag an agent whose exe is not the claude binary, or a claude-named process whose exe differs. Test: fake proc tree with a renamed shell; expect one finding; mutation: skip the exe compare, test fails. No install.
2. auditd execve rule for agent accounts (`-a always,exit -F arch=b64 -S execve -F auid=N -k claude-exec`) plus root-scan reading counts. Test: fixture ausearch output gives a count, no command text. Needs a gsu step and the user's yes; rule 6 not needed (auditd is in the distro).
3. Sandbox fail-closed check: flag when a managed or user settings file lacks sandbox.failIfUnavailable. Test: settings copy with and without it.
4. Denied-call rule: activity rule for tool calls the permission layer denied (count per day). Test: transcript fixture with a denial.
5. Failed-login count from the journal (sshd), counts only. Test: fixture journal.
6. Prctl audit rule (S5): only after card 2 proves execve logging is quiet enough.
7. Tool-call anomaly tools (Drift, Cylestio Monitor, Langfuse, Bifrost were named in one search): third party, not vetted. Rule 6 review first; not recommended now, the fixed rules in activity-rules/ cover the known patterns.

## Reddit (community opinion, not official docs)
Query: r/selfhosted, sandboxing AI coding agents, egress limits. Three threads read; none discusses sandboxing, network isolation or egress, so the table's sandbox and egress rows get no Reddit support or dissent. Counts are single comments with score 0 to 3: weak evidence. Threads: reddit.com/r/selfhosted/comments/1yxz6vu and /1yxeam7 (1yxz8b3 was off-topic).
- Run on an isolated branch and review the diff before merge; a phone is a poor place to review diffs (2 comments, thread 1yxz6vu). Fits our PR-gate flow; no new card.
- Trust comes from following changes and testing restores (2 comments, 1yxeam7). We have restore checks; no gap seen.
- Healthchecks-style alert on cron jobs that fail or never run (2 comments, independent users). Gap to check: do our timers alert on a missed run? Candidate card 8, needs a look at the timer alarms first.
- Warnings: AI scripts run unattended as root, a 10,000-line script applied after only an AI QA pass, an AI broke a network map (3 separate comments). Supports the gsu plan-then-audit rule already in place; no new card.
- Log every AI change in a wiki (1 comment). We keep the server changelog; have.
- Ollama context default can be 4k and older messages drop silently (1 comment). Not relevant to our setup.
No tool from these threads is recommended; none passed rule 6.

## Not done
Fold in the r/linuxadmin and r/sysadmin summaries (posted on #4206, not used yet), Stack Exchange review, user-history checks of commenters, "TOPIC github" second search beyond the one agent-monitoring query (it named projects in item 7, unverified).
