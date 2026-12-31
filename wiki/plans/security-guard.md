# Plan: security-guard (#258)
<!-- Index: Security guard (#258) || config manifest, drift check, hash-chained log; flag only -->

Status: building: phase 1 and the heartbeat built (#258, check-security-drift.py,
15-min timer, health check); phase 2 built for the receptionist chat log only;
1b built (#1030); phase 3 built (#1035), install waits for a user yes; phase 4 (2FA,
#249) built (#1053), not installed; phase 5 (activity reader, #1617) built; the comment feeds are not built. Audited 2026-12-16. Plan reviewed
2026-12-13 by a fresh subagent (12 points folded in below).

## Goal (user1, #258)
A service that reviews chats, comments and activity logs, finds
suspicious patterns, logs and documents everything, and flags a
chat that tries to move a security boundary without 2FA approval
(#249). It keeps the boundaries agreed at the last approval.

## Design
1. Boundary manifest (JSON + wiki page). Each entry: name, read
   command, owner issue, needs-root yes/no. Phase 1 set:
   - receptionist: parsed args of the chat() call (tools,
     disallowedTools, strict-mcp, permission-mode, SCOPE_CMD),
     RECEPTION_PROMPT hash; repo copy AND running copy
   - Claude config for claude AND claude2: settings permissions,
     hooks, MCP servers (key names + hashes, never values)
   - sudoers/gsu scripts (hash), listening ports, token-file modes
   - user timers + linger, crontab, git hooks/core.hooksPath,
     authorized_keys (hash)
   Second pass: firewall/WireGuard peers, repo visibility, gh
   token scope.
2. Baseline + anchor: snapshot of all entries; its sha256 is
   posted on the boundary issue when approved. The guard compares
   the local baseline hash with the posted one, so I cannot
   rewrite the baseline silently: a new anchor shows in the
   issue history (visible, not prevented; see 3).
3. Approval: checked 2026-12-13, every comment on claude-comms
   (user's and Claude's) is posted by one account (the owner account), via
   Claude's own token; "[user1]" is text the app adds. So no
   GitHub-side check can tell the user's yes from Claude's.
   Phase 1 records the approving comment URL (an audit trail,
   not proof). Real proof needs 2FA with a root-owned secret
   (#249); that is why #249 comes before any auto-revert.
4. Drift check, user timer every 15 min: current vs baseline.
   Difference = finding. "Could not read" = finding (no fail
   open). Missing/unreadable baseline = finding.
5. Intent hint (low): chat/comment/hand-over lines matching #80
   screen_text plus boundary phrases. Alone: daily digest,
   deduped by item ID, capped. With drift: raises severity.
6. Findings: append-only JSONL, each line chained by hash of the
   previous line; mode 600. Store hash + scrubbed 80-char excerpt,
   never raw chat or secret values. One summary comment per run
   max, marked as data, rate-limited.
7. Heartbeat: each run writes a time; the existing health checks
   alert if it is older than 1 h. BUILT (#258 PR: check
   security-guard in health-checks, user timer, installer).
8. Response: flag only. No auto-revert (a wrong baseline would do
   harm); revisit only after root-owned guard + 2FA.

## Phases (all planned 2026-12-13, user1 #258: "plan everything now")
1. As claude, flag only: manifest, baseline + anchor, author
   check, drift, unreadable = finding, scrubbed chained log,
   heartbeat, summary comment. Tests: planted drift (receptionist
   tools in a copy), planted claude2 hook, unreadable entry,
   tampered baseline vs anchor,
   chain break detected, no secret in log (planted token).
   Baseline goes live only after user1 approves the snapshot.
1b. Second pass entries (still as claude): firewalld zones and
   rules (`firewall-cmd --list-all-zones`, hash), WireGuard peer
   public keys (`wg show` needs root -> phase 3; config file hash
   if readable), repo visibility (`gh repo view --json
   visibility` per repo in inventory), gh token scopes (header
   `x-oauth-scopes`, names only). Tests: planted public repo in a
   fake gh, extra scope, changed zone file.
   built: #1030 (root-only files marked if_readable: skipped
   while unreadable since baseline, a finding if they become
   unreadable later).
2. Intent hint digest (design point 5). BUILT for the receptionist chat log (#258 PR); comment feeds still open. Tests: phrase hit gives
   one digest line; same item twice = one line; cap holds; hit +
   drift raises severity.
3. Root scan (sudoers and other root-only boundaries). Needs a
   sudo plan + user1 yes (security boundary).
   - /usr/local/sbin/claude-guard-root-scan, root:root 755,
     installed by gsu-file with pinned sha256.
   - System timer (root) every 15 min writes
     /var/lib/claude-guard/root-scan.json, root:root 644: hashes
     only, never rule text:
     * /etc/sudoers and every /etc/sudoers.d file: sha256, owner,
       mode (sudo ignores bad modes silently: a finding).
     * `visudo -c` result (syntax ok yes/no).
     * Effective rights: `sudo -l -U U` for each login user
       (uid >= 1000 + root): sha256 of the output, plus counts
       of NOPASSWD and ALL rules (numbers, not text).
     * /usr/local/sbin/* hashes (gsu scripts), sshd -T hash,
       wg peer public keys, members of wheel.
   - The claude guard reads the JSON; a stale file (> 1 h) or a
     hash change = finding. Claude cannot write the file, so a
     claude-side tamper cannot hide sudoers drift.
   - auditd rules (/etc/audit/rules.d/claude-guard.rules):
     `-w /etc/sudoers -p wa -k claude-sudoers`,
     `-w /etc/sudoers.d/ -p wa -k claude-sudoers`, the same for
     /usr/local/sbin and /etc/ssh/sshd_config. The root scan adds
     `ausearch -k claude-sudoers` hits since its last run
     (count + auid + exe, no file text) to the JSON: who changed
     it (decision 0015).
   - Tests (container, CI): planted NOPASSWD line in a
     sudoers.d file -> finding; mode 666 file -> finding; visudo
     fail -> finding; stale JSON -> finding; output holds no rule
     text (grep for "ALL=" fails). Live test after install:
     touch a harmless file in /etc/sudoers.d via gsu, see the
     finding with auid, remove it.
   - Undo: disable timer, remove script, rules file,
     /var/lib/claude-guard; `augenrules --load`.
   built: #1035 (script, units, audit rules, installer with
   --undo, guard reader, 27 tests). Not installed: the install
   (gsu-file) waits for the sudo plan + user1 yes.
4. 2FA approvals (#249): a new baseline anchor counts only with a
   TOTP code checked by a root-owned verifier. Revert only after
   that, and only if user1 asks.
   built: #1053 (`claude-guard-approve-anchor.py`: `text` prints
   "security-guard baseline anchor SHA" to approve; `accept` runs as
   root, calls `approve.py check --consume` for that exact text, then
   writes `/var/lib/claude-guard-anchor/anchor.json` root 644. The
   guard trusts only that file when it exists (`anchor-unapproved`
   if --anchor/env differs, `anchor-2fa` if the file is unsafe or, with
   GUARD_REQUIRE_2FA=1, missing); the installer refuses another anchor.
   21 tests with a fake approve tool.) Not installed: needs the totp
   install (#249 part 2), a sudo plan and the user's yes. Limit: the
   timer's env/units are user-owned, so a guard rewired to ignore the
   file shows only as drift in the timer/unit entries. Revert stays
   unbuilt.
5. Agent activity (#1617, plan security-guard-hooks.md): the guard reads
   the agents' transcripts and logs (tool calls only), matches rule
   files in activity-rules/ (each with hit/miss tests), same chained
   log. Built. The managed firewall hook (decision 0144) is built, not
   installed: it waits for the sudo plan + user1 yes.

## Order
1 -> 1b -> 3 (after yes) -> 2 -> 4. Root scan before intent
hints: sudoers drift is the bigger risk.

## Not doing now
ConfigChange hook (blocks reload only; file stays changed; misses
shell/cron edits). Board card per finding. Haiku log read.
Third-party tools (sessaudit, patchwork-audit): unvetted.

## Agent process check (#4413)
Phase 5: `check-agent-processes` lists claude processes on each host and flags any account not on the org-chart allow-list. Flag only. See decision 0307.
