# #258 security-guard: research (2026-12-12 CST)
<!-- Index: Security guard research (#258) || reuse map, hook facts, similar projects -->
Goal (user1, #258): service reviews chat, comments, activity
logs; flags chat-driven security-boundary changes lacking 2FA
(#249) approval; logs everything; restores boundary agreed at
last 2FA confirmation.
Trigger case: receptionist web access (#117 B) was being built
from a chat pick; paused, no access granted (checked).

Existing pieces to reuse:
- receptionist screen_text (#80, plans/receptionist-screen.md)
- app-audit.jsonl (#177), agent-firewall (decision 0033)
- security logging/auditd (decision 0015), gsu audit (#106)

Official (code.claude.com/docs/en/hooks, via web-fetch):
- ConfigChange hook: fires when settings change in a session;
  matchers user/project/local/policy_settings, skills; exit 2 or
  decision:block skips the reload, but file stays changed;
  policy_settings cannot be blocked.
- Hooks fail OPEN on crash/timeout; "onFailure":"block" (v2.1.295+)
  makes them fail closed.

Community (Reddit via quarantine, anecdotal, thin):
- r/LocalLLaMA: folder name steered an agent 4/10 times.
- r/ClaudeAI PSA: crashing PreToolUse hook does not block.
Existing projects (web search; not vetted, rule 6 needed):
- github.com/JSLEEKR/sessaudit: audits Claude Code session logs
  vs YAML policies.
- github.com/jonogitty/patchwork-audit: hook-based tamper-evident
  audit trail, risk classification.
- Grafana agento11y (blog). Apache Magpie permission-audit.
Idea: baseline = hashes/snapshot of boundary files signed at
last 2FA approval; guard diffs current vs baseline on a timer
+ ConfigChange hook; finding -> log + issue comment + revert
proposal (revert itself needs approval? decide in plan).
