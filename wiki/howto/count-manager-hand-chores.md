# How to count the manager's hand chores (#4580)
<!-- Index: Count the manager's hand chores || method and tool: tool calls by chore, calls and minutes (part of #1728) -->

Why: on 2026-12-28..30 the manager made 11063 tool calls on hand work; 2935 fell into `other-bash`. A chore that has a name can get a tool; a chore in `other-bash` cannot. Count first, then automate the biggest.

## Method (what the tool does)

1. Read every assistant `tool_use` from the Claude transcripts (`~/.claude/projects/*/*.jsonl`). A line with no timestamp is skipped.
2. A Bash command is matched against one regex per chore, in order; the first hit wins. Read, Grep and Glob count as `code-read`; Edit and Write count by path (`edit-wiki` under wiki/, else `edit-code`). Anything left in Bash is `other-bash`.
3. Minutes = the gap to the next call (all files merged by time), capped at 10. The last call gets 0.

The regex list is `CHORES` in `tools/count-hand-chores`. Finer chores (evidence, cleanup, steps, worktrees) split `other-bash`; the goal is `other-bash` under 10 percent of calls.

Baseline (2026-12-28..30, minutes): other-bash 630, pr-review 598, code-read 483, items 476, board 178, alarm-dig 114, delegate 70, qa-notes 55.

## Run

    tools/count-hand-chores
    tools/count-hand-chores --by-day
    tools/count-hand-chores --dir D

Run it from the manager's clone: by default it reads only the project dir of the current directory, so the receptionist's and auditor's calls are not counted (#4684). `--project P` picks another project dir, `--all-projects` reads all of them.

First: last 24 h. Second: a table per day. Third: another directory. Also --hours N and --now ISO.

It prints chore names and numbers only, never transcript text. Test: `tests/test_count_hand_chores.sh` (fixture `tests/fixtures/hand-chores/transcript.jsonl`).

## Daily run and session fact (#4688, part of #4684)

`tools/count-hand-chores --fact` prints one line: `Hand work 24h: N calls, M min; top CHORE P%; other-bash Q%`. The clock user job `write-hand-chores-fact` (06:00 Chicago) saves it to `~/.local/state/claude-setup/hand-chores.fact` (only when the count worked). `show-session-facts.sh` shows it; over 36 h old it says STALE, so a dead job is visible. Test: `tests/test_hand_chores_fact.sh`.

Later slices: the daily post (#4580), delegate rows, a correction case.
