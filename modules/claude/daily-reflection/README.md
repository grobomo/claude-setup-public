# claude/daily-reflection

Daily reflection on the issues (#206). Plan: [daily-reflection.md](../../../wiki/plans/daily-reflection.md)

Status: stages 1-3, posting and the daily timer built.

## Parts

- `collect-issue-facts.py`: stage 1, the counts and times (no model).
- `label-issue-types.py`: gives open issues a type label.
- Run hourly by the clock job `modules/clock/user-jobs.d/label-issue-types` (`--max 300`, #2526).
- `run-daily-reflection.py`: stages 2-3, the patterns and proposals.
- `retro_inputs.py`: the user's six retro questions (#3936): job, secretary and friction inputs, and the answers.
- `friction_trend.py`: daily friction history and the rising-trend check (#2230).
- `run-periodic-reflection.py`: weekly, monthly and yearly reflection (#2230).
- `post-daily-reflection.py`: posts the cards and the comment.
- `score-manager.py`: the manager scorecard.
- `router_history.py`: shared reader for `router-history.jsonl`.
- `install-daily-reflection.sh`: creates the issue and env file, turns the job on.
- `tests/`: one test per script (`test_retro_questions.py` for the retro), plus the installer, timer and service env checks.

## Stage 1: facts (no model)

    S=collect-issue-facts.py
    python3 -I $S OWNER/REPO --days 1

Counts per type label (ux, process, infra, research, bug), closed and reopened cards, median hours in each board column before a move. Since #2086 also new, closed and open issues per opener (the speaker tag on the body's first line, e.g. `[L4 router]`, else `untagged`; top 8) and "New issues under a named opener: N of M". `--json` for the next stage. Exit 0 ok, 2 error. Needs gh with read access.

## Stage 1: type labels (#366)

    S=label-issue-types.py
    python3 -I $S OWNER/REPO --dry-run

Gives open issues with no type label one of ux, process, infra, research, bug, so the counts above are real. Never replaces a label: it skips any issue that has a type label and only runs `gh issue edit --add-label`. Title keywords first (free, e.g. `crash|fails|broke` gives bug), then Haiku calls (`claude-haiku-5-5`, no tools, 50 issues per call, each capped at $0.3; the run stops after the first failed call) for the rest; an answer that is not exactly `N TYPE` with one of the 5 types is skipped. At most 300 issues per run (`--max N`, #1060). The reflection run calls it first and keeps its output in DATE/labels.txt; a failure there never stops the run. The 5 labels must exist in the repo (plan step 1); a missing one shows as a `fail #N` line. Exit 0 ok, 2 error.

Hourly run (#780, #2526): the clock job `modules/clock/user-jobs.d/label-issue-types` (every 4 ticks) reads REFLECTION_REPO from the installer's env file and runs the script with `--max 300`. The old timer and service are gone. The daily call stays. Add-only, so labels people set are safe. Output: the clock log; look for "model failed" lines.

## Stages 2-3: patterns and proposals (models)

    S=run-daily-reflection.py
    python3 -I $S OWNER/REPO --days 1

Gathers the day's inputs into a work folder (facts, new RCAs, new lessons, Stop-hook bursts, how questions were answered, and since #2400 the card flow from `tools/report-card-flow` (flaps, rework) in `card-flow.txt`; a failed run is one line there). Then two `claude -p` runs with read-only tools (Read, Grep, Glob), no MCP, in a 250 MB memory scope:
- stage 2 (Sonnet): up to 5 recurring problems, each with evidence;
- stage 3 (Opus): 1-3 process changes, each with cost, benefit and a one-week test.

Writes facts.md, patterns.md and proposals.md under ~/.local/state/claude-setup/reflection/DATE/, and appends both costs to costs.log there. Posts nothing itself (see Posting). Budget caps: $1 (stage 2), $2 (stage 3); a dry run cost about $0.54. Exit 0 ok, 2 error.

Cost check (#1027): `tools/report-reflection-cost --days 7` reads costs.log and the day folders: runs ok, failed and skipped, mean and max per stage against these caps, the total, then a verdict (OVER at 80% of a cap or after a failed run).

## Retro questions (#3936)

The run asks the user's six retro questions, word for word: which scheduled tasks were most and least useful, the same for unscheduled tasks (what the user asked or the secretary handed over), what felt frustrating, any changes, what you are grateful for today, what you are proud of today. Inputs written to the day folder, no model: `jobs.txt` (per job log lines and failure lines from the deploy-main log, the merge sweep and planner journal units via `journalctl --user`, watchdog alarms (epoch time, read as a local date)), `secretary-day.txt` (items by kind and status, closing notes, longest wait, from secretary.db), `friction.txt` (hook refusals by rule). One Sonnet call (cap $0.4, inside stage 2's $1: stage 2 itself is now capped at $0.6) answers only the questions that have data, each fact cited as (evidence N: FILE line M); a question without data says "no data" in code, never a guess. Writes `retro.md`; the posted comment includes it. The worker exit survey (sister card) is read if `worker-exit-survey.txt` is in the folder.

## Friction trend and periodic reflection (#2230)

Decision 0303. `friction_trend.py record` appends one line a day (counts and the 60-character block reasons from `tools/count-transcript-friction`) to `~/.local/state/claude-setup/friction/history.jsonl` (mode 640); `check [--post]` compares the last 7 days with the 7 before per user and per reason and files one secretary alert per user when blocks rise 50% or more and by at least 5 (not under 14 days of history; at most one a week per user); `text` prints the numbers. Other users' files: env `FRICTION_HISTORIES` (space separated) in daily-reflection.env. The daily-reflection job runs `record` and `check --post` first.

`run-periodic-reflection.py weekly|monthly|yearly OWNER/REPO` runs the same two stages as the daily reflection on the week's daily findings plus the trend, the month's weekly findings (day 1 only), or the year's monthly findings (1 January only), into `STATE/weekly|monthly|yearly/NAME`. `proposals.md` has an "Ideal system" section and 1 to 3 ideas; `post-daily-reflection.py` posts it and files one yes|no card per idea. Jobs `weekly-reflection`, `monthly-reflection`, `yearly-reflection` in the shared timer; the installer turns all four on. Tests: `tests/test_friction_trend.py`, `tests/test_periodic_reflection.py`.

## Manager scorecard (#325)

    S=score-manager.py
    python3 -I $S OWNER/REPO
    R=OWNER/REPO
    P=OWNER/PUBLIC
    python3 -I $S $R --pr-repo $P

Scores the manager, not the workers, on the last 24 h. Time the manager was usage-limited (5h or weekly at 100 %, read from usage-limits.csv, env USAGE_CSV) is cut from secretary item waits and watchdog streaks, and shown as "- info: manager usage-limited N min (weekly|5h)" (#781); no CSV gives "- no data: usage limits" and the old numbers. One line each, "- ok:", "- OVER:" (over its limit) or "- no data:":
- idle: worker minutes in router state `cap` or `start-fails` (free worker, cards it could take), only while `queued_ok` is not empty (#1061). Source: `router-history.jsonl`, one heartbeat line per router run, appended by `wake-idle-claude.sh`. A gap over 5 min between runs counts 5 min.
- starved: share of worker time in state `no-cards` (free worker, nothing it may take), same file, read by `router_history.py` (a beat counts at most 15 min). OVER above `SCORE_STARVE_PCT` (20) percent; "no data" without history (#916).
- PR wait: hours since the oldest open worker PR (branch `claudeN/...`, N 2-9) was opened (`gh pr list`); a draft is a PR held on purpose and is not counted (#2663). Looked up in `--pr-repo R`, else env `PUBLIC_REPO`, else the board repo (#730); the run passes `PUBLIC_REPO` on.
- item wait: the longest secretary item wait (created, or due for a reminder, until closed or now) that ran into the window. While the replies switch (`STATE/cutover/replies`) is `new` or `retired`, an open comment or issue item belongs to the hub, not the manager, and is not counted; a closed one still is (#2087).
- watchdog (#477): office watchdog alarms in the window from `watchdog.log` (written by `office-watchdog/check-office.py`, read only): count, top 3 by check, longest alarm streak. An alarm is one streak of a key, from its first `seen` to `fixed` (or its last `seen`). OVER at 30+ min. A missing or empty log is "- no data: watchdog: no log"; malformed lines are skipped and counted.
- L2 answers (#501): count of `l1.log` entries (written by `l1-support/triage-issue-with-l1`) with `"auto_ask": true` in the window; info only, never OVER. Env `L1_LOG`. A missing log is "- no data: L2 answers: no log"; malformed lines are skipped and counted.

Limits (env): `SCORE_IDLE_MIN` 30, `SCORE_PR_HOURS` 4, `SCORE_ITEM_MIN` 60, `SCORE_ALARM_MIN` 30. Starting values; tune them after a week. The reflection run writes it to DATE/scorecard.md (stage 2 reads it too); the post step adds it to the comment and turns each "- OVER:" line into a "Reflection: scorecard: ..." card in Queued (for the manager, no ask).

Idle counts a beat only when its `queued_ok` list (the heartbeat) is not empty: no worker-ok card queued means nothing was waiting (#1061). Old rows without the key count as before.

## Posting

    S=post-daily-reflection.py
    D=~/.local/state/claude-setup
    R=$D/reflection
    T=OWNER/NAME#N
    python3 -I $S $R/DATE $T

One card per proposal (`## N. TITLE` in proposals.md) in "Queued", for the manager (decision 0069, #584): no user ask. Each ends "Manager decides: accept (spec it, worker-ok) or reject (close with a decision record)." Then one comment on the pinned issue: facts, patterns, card links, cost. Cards made are listed in DATE/cards.txt, so a retry after a failed comment makes no duplicates; DATE/posted stops a second post. Exit 0 ok, 2 error.

## Install (daily, 05:00 America/Chicago)

    I=install-daily-reflection.sh
    sh $I OWNER/NAME

Creates and pins a "Daily reflection" issue once, writes `~/.config/claude-setup/daily-reflection.env` (mode 600, not in the repo), turns on the daily-reflection job of `weekly-report.timer` (#1864, 05:00 Chicago). The job runs the reflection, then posts only if it succeeded. Optional: add `SIGNALS_ISSUE=OWNER/NAME#N` to that env file and on Sundays the service first posts `tools/report-worker-signals 7` there (a failure never blocks the reflection). A failed run shows on the todo app's Schedule page. The service also loads `~/.config/claude-setup/board.env` (optional) so the timer run gets `PUBLIC_REPO`, the repo the scorecard looks in for the PR wait (#745). Undo:

#786: if the secretary refuses the post because the log issue has an open ask (for example a QA "How to test" ask), the poster repeats that ask marker as the last line and retries once; any other refusal still alerts and exits 2. `board qa-backfill` and `qa-close` skip the issues named in `REFLECTION_ISSUE` and `SIGNALS_ISSUE` in that env file.

Facts-only fallback (#2120): a part the claim gate still refuses is posted as facts only. Since #4077 (RCA 0042) that list goes out in chunks of `MAX_CLAIMS` - 1 facts (the limit is read from `tools/check-claims`, the intro is one claim); chunks already posted are listed in DATE/facts-chunks-posted, so a re-run posts only the rest. Since #4101 (RCA 0051) each `wiki/PATH.md:LINE` the comment quotes (for example an RCA line) is added as its own Evidence entry when the gate accepts it. A cite `(evidence N: rca/F.md line L)` of the day copy becomes `wiki/rca/F.md:L` when that line matches main (#4333), and a line that is only a quote plus such a wiki cite is posted as `PATH:LINE says: "TEXT" (evidence J)`, so the gate's code pass checks the quote against the line (#4340). Test: `tests/test_daily_reflection_quotes_rca.sh` (repo root).

    cd modules/claude/weekly-report
    I=install-weekly-report.sh
    sh $I --off daily-reflection

## Test

    cd tests
    sh test_collect_issue_facts.sh
    sh test_label_issue_types.sh
    sh test_run_daily_reflection.sh
    sh test_post_daily_reflection.sh
    sh test_score_manager.sh
