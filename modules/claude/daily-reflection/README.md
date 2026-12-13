# claude/daily-reflection

Daily reflection on the issues (#206). Plan: [daily-reflection.md](../../../wiki/plans/daily-reflection.md)

Status: stages 1-3, posting and the daily timer built.

## Stage 1: facts (no model)

    S=collect-issue-facts.py
    python3 -I $S OWNER/REPO --days 1

Counts per type label (ux, process, infra, research, bug), closed and reopened cards, median hours in each board column before a move. `--json` for the next stage. Exit 0 ok, 2 error. Needs gh with read access.

## Stages 2-3: patterns and proposals (models)

    S=run-daily-reflection.py
    python3 -I $S OWNER/REPO --days 1

Gathers the day's inputs into a work folder (facts, new RCAs, new lessons, Stop-hook bursts, how questions were answered). Then two `claude -p` runs with read-only tools (Read, Grep, Glob), no MCP, in a 250 MB memory scope:
- stage 2 (Sonnet): up to 5 recurring problems, each with evidence;
- stage 3 (Opus): 1-3 process changes, each with cost, benefit and a one-week test.

Writes facts.md, patterns.md and proposals.md under ~/.local/state/claude-setup/reflection/DATE/, and appends both costs to costs.log there. Posts nothing itself (see Posting). Budget caps: $1 (stage 2), $2 (stage 3); a dry run cost about $0.54. Exit 0 ok, 2 error.

## Posting

    S=post-daily-reflection.py
    D=~/.local/state/claude-setup
    R=$D/reflection
    T=OWNER/NAME#N
    python3 -I $S $R/DATE $T

One card per proposal (`## N. TITLE` in proposals.md) in "Waiting on user", each ending in a `yes|no` ask: nothing changes without a yes. Then one comment on the pinned issue: facts, patterns, card links, cost. Cards made are listed in DATE/cards.txt, so a retry after a failed comment makes no duplicates; DATE/posted stops a second post. Exit 0 ok, 2 error.

## Install (daily, 05:00 America/Chicago)

    I=install-daily-reflection.sh
    sh $I OWNER/NAME

Creates and pins a "Daily reflection" issue once, writes `~/.config/claude-setup/daily-reflection.env` (mode 600, not in the repo), turns on `daily-reflection.timer`. The service runs the reflection, then posts only if it succeeded. Optional: add `SIGNALS_ISSUE=OWNER/NAME#N` to that env file and on Sundays the service first posts `tools/report-worker-signals 7` there (a failure never blocks the reflection). A failed run shows on the todo app's Schedule page. Undo:

    U=daily-reflection.timer
    systemctl --user disable --now $U

## Test

    cd tests
    sh test_collect_issue_facts.sh
    sh test_run_daily_reflection.sh
    sh test_post_daily_reflection.sh
