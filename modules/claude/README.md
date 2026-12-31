<!-- Index: modules/claude README || what each claude module does, how to test it (#2375) -->
# Claude modules

Setup parts for running Claude Code unattended on a server. Each directory has its own README with the details; this page only says what each one is for. Part of #1728.

## Directories

- `alarm-agent/`: triages watchdog alarms into worker cards (timer).
- `audit-manager-day/`: daily read-only audit of the manager's work (clock job).
- `claude-user/`: creates the non-admin Unix account Claude runs as.
- `continuous-work/`: hooks, timers and tools that keep Claude working until interrupted.
- `daily-reflection/`: daily summary and labelling of the issues (timer).
- `gsu-run/`: time-limited sudo for Claude, with a plan and an audit.
- `hide-pr-attribution/`: hides the "Generated with Claude Code" line in PRs.
- `install/`: installs Claude Code and checks the binary is the released one.
- `lock/`: one Claude at a time (RAM limit); the `cl` launcher.
- `major-digest/`: twice-daily digest comment of major events.
- `manager-hand-work-guard/`: hook that refuses hand work in the manager session; delegate it.
- `office-watchdog/`: checks every Claude (manager and workers) and logs problems.
- `research/`: web and Reddit research tools and skills.
- `role-agents/`: role agents with memory; files role cards.
- `second-claude-user/`: tools for a second Claude account on the same server.
- `subagent-models/`: cheaper default models for subagents.
- `sudo-window/`: symlink to `gsu-run/` (older name).
- `usage/`: usage report and status line for Claude Code limits.
- `weekly-report/`: one timer that runs the report jobs.

## First steps

1. Read the README in the directory you want.
2. Run its `install-*.sh` (most are idempotent; `claude-user/` and `gsu-run/` need root, so go through the gsu flow).
3. Run its tests (below) to check it worked.

For Claude Code itself, start in `install/`:

```
sh modules/claude/install/\
install-claude-code.sh
sh modules/claude/install/\
verify-claude-code-install.sh
```

The second command prints whether the `claude` binary matches Anthropic's signed release (exit 0 = verified).

## Tests

Each module keeps tests in its own `tests/` directory. Run everything with `tools/run-local-tests`. This page's own test: `bash tests/test_readmes_name_their_parts.sh` (fails if a top-level entry is not named above).
