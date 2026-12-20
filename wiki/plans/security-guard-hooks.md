# Plan: guard reads all agent activity; firewall hooks that stay on (#1617)
<!-- Index: Security guard hooks and activity (#1617) || managed firewall hook, activity reader, sudo plan -->
Topics: security

Status: built, not installed (#1617). Part of #1420. Extends [security-guard.md](security-guard.md) (phase 5) and decision 0144.

## Part A: the guard reads agent activity (built)
`check-security-drift.py activity` (and `check --activity SPEC`, used by the 15-min unit) reads, read only, with a per-file byte offset:
- Claude transcripts (`~/.claude/projects/**/*.jsonl`): tool calls only (Bash command, written file path, URL).
- plain log files (the firewall hook's deny log; router and secretary logs when given).
Each action is matched against `modules/monitoring/security-guard/activity-rules/*.json` (id, kinds, pattern, severity, why, hit and miss strings; a rule without both is refused, `tests/test_activity_scan.sh` runs them all). A repeating pattern becomes one new rule file: that is the "writes tools to automate" step. Findings go in the same hash-chained, scrubbed (80 chars, secrets cut) log; high ones exit 1 like drift. Unreadable file or dir = finding. At most 50 per run.
Open: the other agents' transcripts live in their own homes. Reading them needs a read grant (user: group read on their `.claude/projects`, or the guard runs the same user); put the dirs in `GUARD_ACTIVITY` / the unit's `--activity` list. Router/secretary logs: add the paths the same way (they need no code).

## Part B: hooks that cannot be disabled (built, install waits)
See decision 0144. Sudo plan (security boundary: run only after the user's yes), one gsu-file step with the pinned sha256 of `install-managed-hooks.sh` from the merged main, which copies: The installer also checks the sha256 of the source files against pins inside itself (`--print-pins` after an approved edit), so a changed worker-writable tree is refused. The managed command is `/usr/bin/python3 -I SCRIPT`.
1. `modules/agent-firewall/hooks/firewall-pretooluse.py` -> `/usr/local/lib/claude-firewall/` (755, root:root)
2. `modules/agent-firewall/agent_firewall.py` -> same folder (644)
3. `quarantine.py` (644) and the safe tools `fetch-url-safely`, `summarize-url-quarantined`, `scan-agent-handoff` (755) -> same folder. The hook allows a safe tool only by its exact path in `/usr/local/lib/claude-firewall/` (a copy planted in any other `modules/agent-firewall` dir is not trusted).
4. `modules/agent-firewall/managed-settings-firewall.json` -> `/etc/claude-code/managed-settings.d/50-claude-firewall.json` (644)
Undo: `install-managed-hooks.sh --undo`. After it: re-run `check-security-drift.py baseline` (new entries `claude-managed-settings`, `firewall-hook-files`) and get the anchor approved.
Live check after install (the only proof of enforcement): in a session with `disableAllHooks: true` in user settings, ask for a WebFetch; it must be denied with the firewall message and a line must appear in `firewall-hook.log`; `/status` shows the managed source.

Docs checked (code.claude.com, 2026-12-19): hooks page: command-hook field `args` ("When present, `command` is resolved as an executable and spawned directly with `args` as the argument vector, with no shell involved"); `onFailure` ("Whether the action that triggered the hook goes ahead when the hook fails: `"continue"` or `"block"`", needs v2.1.295 or later); managed-settings page: "Claude Code merges `managed-settings.json` first, then every `*.json` file in the directory in alphabetical order" for `managed-settings.d/`, which sits in `/etc/claude-code/` on Linux. All three are documented, so none is a guess.

Hook rules for curl/wget (tripwire): the fetcher must be the first word of its command (no `VAR=x`, `env`, `command`, `exec` before it; only shell keywords such as `if`/`until`), every flag must be on a per-tool allowlist (no attached values, `-x`, `-K`, `-i`, `-e`, `--url`), every other word a loopback URL. Downloaded files over 1 MB are denied, not half-scanned. The env overrides (`FIREWALL_*`) work only for a copy outside `/usr/local/lib/claude-firewall`.

## Not yet
`allowManagedHooksOnly`; Bash reads of downloaded files (`cat`); the router/secretary log paths; a hook on MCP tools.
