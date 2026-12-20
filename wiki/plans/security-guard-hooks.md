# Plan: guard reads all agent activity; firewall hooks that stay on (#1617)
<!-- Index: Security guard hooks and activity (#1617) || managed firewall hook, activity reader, sudo plan -->
Topics: security

Status: built, not installed (#1617). Part of #1420. Extends [security-guard.md](security-guard.md) (phase 5) and decision 0142.

## Part A: the guard reads agent activity (built)
`check-security-drift.py activity` (and `check --activity SPEC`, used by the 15-min unit) reads, read only, with a per-file byte offset:
- Claude transcripts (`~/.claude/projects/**/*.jsonl`): tool calls only (Bash command, written file path, URL).
- plain log files (the firewall hook's deny log; router and secretary logs when given).
Each action is matched against `modules/monitoring/security-guard/activity-rules/*.json` (id, kinds, pattern, severity, why, hit and miss strings; a rule without both is refused, `tests/test_activity_scan.sh` runs them all). A repeating pattern becomes one new rule file: that is the "writes tools to automate" step. Findings go in the same hash-chained, scrubbed (80 chars, secrets cut) log; high ones exit 1 like drift. Unreadable file or dir = finding. At most 50 per run.
Open: the other agents' transcripts live in their own homes. Reading them needs a read grant (user: group read on their `.claude/projects`, or the guard runs the same user); put the dirs in `GUARD_ACTIVITY` / the unit's `--activity` list. Router/secretary logs: add the paths the same way (they need no code).

## Part B: hooks that cannot be disabled (built, install waits)
See decision 0142. Sudo plan (security boundary: run only after the user's yes), one gsu-file step with the pinned sha256 of `install-managed-hooks.sh` from the merged main, which copies: The installer also checks the sha256 of the three source files against pins inside itself (`--print-pins` after an approved edit), so a changed worker-writable tree is refused. The managed command is `/usr/bin/python3 -I SCRIPT`.
1. `modules/agent-firewall/hooks/firewall-pretooluse.py` -> `/usr/local/lib/claude-firewall/` (755, root:root)
2. `modules/agent-firewall/agent_firewall.py` -> same folder (644)
3. `modules/agent-firewall/managed-settings-firewall.json` -> `/etc/claude-code/managed-settings.d/50-claude-firewall.json` (644)
Undo: `install-managed-hooks.sh --undo`. After it: re-run `check-security-drift.py baseline` (new entries `claude-managed-settings`, `firewall-hook-files`) and get the anchor approved.
Live check after install (the only proof of enforcement): in a session with `disableAllHooks: true` in user settings, ask for a WebFetch; it must be denied with the firewall message and a line must appear in `firewall-hook.log`; `/status` shows the managed source.

## Not yet
`allowManagedHooksOnly`; Bash reads of downloaded files (`cat`); the router/secretary log paths; a hook on MCP tools.
