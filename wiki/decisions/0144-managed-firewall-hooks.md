# 0144: The firewall hook is a managed hook in a root-owned drop-in
<!-- Index: 0144 Managed firewall hooks || PreToolUse hook installed as managed settings, root-owned script; guard flags drift (#1617) -->
Topics: security
Status: proposed (card #1617, P0 #1420; install waits for the user's yes)

## Context

user1 (#1420): "make hooks to ensure agent firewall triggers and make sure those hooks can't be disabled". Today an agent can use WebFetch, WebSearch or `curl` and read a download with no screen, and every agent can edit its own `~/.claude/settings.json`, where hooks would live.

What Claude Code does (code.claude.com/docs, settings and hooks pages, checked 2026-12-19 against claude 2.1.332):
- Managed settings sit above user, project, local and `--settings`; on Linux the file is `/etc/claude-code/managed-settings.json`, plus an optional `managed-settings.d/` drop-in folder. There is no env var or flag to point at another managed file.
- Hooks from user, project and local settings are added to managed hooks, never replace them. `disableAllHooks` set below managed level cannot turn managed hooks off; only the managed level can.
- A PreToolUse command hook that exits with any code other than 2 does not block; `"onFailure": "block"` (v2.1.295+) makes crashes and timeouts block.
- `allowManagedHooksOnly` would also switch off all other hooks (the project's own); not set.

## Options

1. User or project settings hook: the agent can edit or remove it. Rejected.
2. Hook in `managed-settings.json`: root-owned, but one file we would overwrite if another policy uses it.
3. Hook as a drop-in `managed-settings.d/50-claude-firewall.json` (chosen) with the script in `/usr/local/lib/claude-firewall/`, root-owned. A root-owned config that points to a user-writable script would be no protection.
4. `allowManagedHooksOnly`: rejected for now, it breaks the existing project hooks; revisit.

## Choice

Option 3. Hook `modules/agent-firewall/hooks/firewall-pretooluse.py` for WebFetch, WebSearch, Bash and Read: denies the raw fetches, allows loopback curl (allowlisted flags only) and the safe tools installed beside the hook (exact path), screens downloaded files with the shared `scan()`; fails closed. Installer `modules/agent-firewall/install-managed-hooks.sh` (root, `--undo`); sudo plan in wiki/plans/security-guard-hooks.md. Until installed, and afterwards, the guard manifest hashes `/etc/claude-code` and the hook files (`if_readable`: a change or a vanished file is a finding), and `claude-settings` already hashes the user hooks.

## Why / limits

It is a tripwire. A shell can fetch in other ways (python, nc), and the hook cannot stop root. So the guard also reads what agents did afterwards (phase 5, rules in `activity-rules/`), including the hook's own deny log.
Not proven here: the managed file cannot be written without root, so the real enforcement is a live check after the install (plan page).
