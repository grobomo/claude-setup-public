# Plan: security-guard (#258)

Status: draft 2026-12-13; fresh-subagent review done (verdict
"phase 1 with changes"; all 12 points folded in below).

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
   alert if it is older than 1 h.
8. Response: flag only. No auto-revert (a wrong baseline would do
   harm); revisit only after root-owned guard + 2FA.

## Phases
1. As claude, flag only: manifest, baseline + anchor, author
   check, drift, unreadable = finding, scrubbed chained log,
   heartbeat, summary comment. Tests: planted drift (receptionist
   tools in a copy), planted claude2 hook, unreadable entry,
   tampered baseline vs anchor,
   chain break detected, no secret in log (planted token).
2. Intent hint digest.
3. Root-owned script + system timer + auditd watch on boundary
   files (decision 0015: who changed it). Needs sudo plan + yes.
4. 2FA approvals (#249). Revert only after that, if wanted.

## Not doing now
ConfigChange hook (blocks reload only; file stays changed; misses
shell/cron edits). Board card per finding. Haiku log read.
Third-party tools (sessaudit, patchwork-audit): unvetted.
