# claude/audit-manager-day

Daily read-only auditor of the manager's work (#1156, phase 4 of [major-updates-digest.md](../../../wiki/plans/major-updates-digest.md), #1147).

## Parts

- `audit-manager-day.service`: the systemd user unit that runs `tools/audit-manager-day`.
- `audit-manager-day.timer`: starts the service daily at 17:30 America/Chicago.
- `install-audit-manager-day.sh`: writes the env file and turns the timer on (see Install).
- `tests/`: `test_audit_manager_day.sh`, with fake gh, git and claude.

## What it does

At 17:30 America/Chicago, `tools/audit-manager-day` gathers the last 24 h of manager work into `input.md`: merged PRs and their reviews, the manager's comments and issue events on the board, and new wiki/decisions and wiki/plans files on main. A source it cannot read shows as a "could not read" line. It copies the rules (global and project CLAUDE.md, the memory index and its files) into `rules/` next to it, then starts one fresh `claude -p` session.

The session is read-only: tools Read, Grep, Glob, and Bash only for `gh issue view` and `gh pr view`, in `dontAsk` mode (anything else is refused). No Edit, Write, web or MCP. Not `git log` either: its `--output=FILE` option writes a file, so the git history goes into `input.md` instead. The session never sees `~/.claude` itself (credentials live there), only the copies.

Output: `~/.local/state/claude-setup/auditor/YYYY-MM-DD.md`, at most 10 lines "rule broken -> evidence -> suggested fix", or "No findings". The work folder `work-YYYY-MM-DD/` keeps the input for checking.

The 18:00 digest (#1153) prints the section with:

    T=~/claude-setup/tools
    A=$T/audit-manager-day
    $A --digest-section

It prints "Auditor: did not run today" when the day file is missing.

## Install

    M=modules/claude/audit-manager-day
    I=install-audit-manager-day.sh
    sh $M/$I DIR

DIR: the manager's Claude memory folder (has MEMORY.md). The installer writes `~/.config/claude-setup/audit-manager-day.env` once (MANAGER_LOGIN from `gh api user`, AUDITOR_MODEL=sonnet, AUDITOR_TURNS=30, AUDITOR_MEMORY) and turns the timer on. Edit the env file to change the model or turn limit. Budget cap: AUDITOR_BUDGET (USD, default 1).

Check: `systemctl --user list-timers audit-manager-day.timer` shows the next run; `journalctl --user -u audit-manager-day` shows "wrote ...".

Undo: `systemctl --user disable --now audit-manager-day.timer`.

## Test

    S=test_audit_manager_day.sh
    sh $M/tests/$S

Fake gh, git and claude: the input has each source, the day file text is exact, the tool list has no write tool, the digest section and the "did not run" line.
