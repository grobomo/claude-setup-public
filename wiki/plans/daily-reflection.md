# Plan: daily reflection on issues (#206)
<!-- Index: Daily reflection on issues (#206) || built -->

Status: built (steps 1-5, #206, #1027). Cost check 2026-12-17 (#1034): 4 runs in 7 days (first run 2026-12-13), 0 failed, per run mean $0.42, max $0.53, under both caps; no tuning needed. Approved on #206.

Ask (user, #206): "track how many issues are related to UX and
how many are related to other requests" and "schedule some daily
reflection on issues and what lessons can be learned to improve
processes". Plan approved on #206 ("ok").

## 1. Type labels

One type label per issue: `ux`, `process`, `infra`, `research`,
`bug` (`bug` exists already). The counts come from these.
- New issues: labelled when they come in (stage 1 below).
- Old issues: labelled once by the same step (backfill).

## 2. Daily job, 3 stages

`modules/claude/daily-reflection/`, a user timer, once a day
(05:00 America/Chicago). Each stage is `claude -p` in a
memory-capped `systemd-run --user --scope` (same pattern as the
receptionist in `modules/comms-app/serve-comms-app.py`), run one
after the other, read-only tools.

1. Facts (script + Haiku).
   - Script, not a model: counts per label, cards closed,
     reopened cards, time each card spent per column. Exact and
     free, so a model adds nothing here. (Deviation from the
     approved text, which gave counts to Haiku.)
   - Haiku: only picks a type label for unlabelled issues; the
     script applies it with `gh issue edit --add-label`.
   - Time per column: from the Project's status-change events
     in the issue timeline: GraphQL `timelineItems(itemTypes:
     [PROJECT_V2_ITEM_STATUS_CHANGED_EVENT])` gives createdAt,
     previousStatus, status (checked 2026-12-12 on #205 with
     `gh api graphql`; type fields by schema introspection).
2. Patterns (Sonnet). Reads stage 1, new RCAs in `wiki/rca/`,
   new entries in `wiki/lessons.md`, Stop-hook loops in the hook
   log, and the user's "change" answers
   (`tools/report-ask-answers`). Lists recurring problems, each
   with evidence links.
3. Proposals (Opus). Reads stages 1 and 2; proposes 1-3 process
   changes, each with cost/benefit and a test that shows it
   worked.

## 3. Output

- One comment per day on a pinned "Daily reflection" issue:
  counts, top patterns, proposals (phone width).
- Each proposal becomes a card in Queued for the manager
  (decision 0069, #584), with no user ask. The manager
  accepts (spec it, worker-ok) or rejects (decision record).
- Cost per run (`total_cost_usd` from the JSON output) is
  appended to a log the usage report reads.

## 3b. User mood input (#4446)

`tools/score-user-messages` (clock job of the same name) scores each
user message pain, neutral or pleasure with `claude -p` haiku (decision
0313). The job writes
`user-sentiment-day.txt` and `-week.txt` (from `tools/rollup-user-sentiment`)
into the private state dir. Stage 1 reads the day file and Stage 2 the
week file, so patterns can name the exact times of pain or pleasure.
Scores only order and report; they never close or hide a case (0212).

## 4. What it replaces

`plans/self-management.md` section 3 planned a twice-daily
self-review (`review-claude-environment.sh`). It was never built
(no script, no timer, checked 2026-12-12 with `find` and
`systemctl --user list-timers`). This job takes its place; the
environment health checks from that section move into stage 1
as a short "system" block. The 6-hourly deep GitHub review
(`secretary review-due`) is hygiene, not reflection: it stays.

## 5. Steps

1. Labels: create them, backfill (Haiku, one batch), check the
   counts by hand on 10 issues.
2. Stage 1 script with tests (fake gh).
3. Stages 2 and 3 prompts; one dry run, output to a file only.
4. Timer + pinned issue; server changelog row.
5. After 3 days: compare cost with the token budget; tune.

## Test

- Labels: every open issue has exactly one type label.
- Stage 1: tests with a fake gh (counts, reopened, column time).
- Dry run: output fits 38 columns in code blocks, has links,
  1-3 proposals.

## Progress (2026-12-12)

- Steps 1-3 done (stage 1: 757025f; stages 2-3 dry run cost about $0.54).
- Step 4 built: `post-daily-reflection.py` (one `yes|no` card per proposal, one comment on the pinned issue), `install-daily-reflection.sh`, service + timer at 05:00. Deviation: the service posts only after a successful run; a failed run shows on the Schedule page instead of a comment.
- Step 5 (cost check) due 2026-12-15.
- 2026-12-13 (#325): manager scorecard added to the run and the post (`score-manager.py`, README section "Manager scorecard"): idle worker minutes, oldest worker PR, longest secretary item wait; over-limit lines become Queued cards.
- 2026-12-14 (#366): the type-label step (section 1, stage 1 Haiku) was never built; 93 of 93 new issues had no type label. Built: `label-issue-types.py`, called first in the reflection run (keywords, then one Haiku call, add-only, 50 per run).
- 2026-12-17 (#1027): step 5, part 1. Section 3 said costs.log feeds "a log the usage report reads"; nothing read it (`grep costs.log modules/claude/usage` finds nothing). Built `tools/report-reflection-cost [--days N]`: runs ok, failed and skipped, mean and max per stage against the caps ($1 Sonnet, $2 Opus), total, verdict ok, OVER or no data. OVER when a stage reached 80% of its cap or a run failed. Budget used: the per-run caps, since the plan names no daily or weekly figure. A worker cannot read the manager's state folder, so the measured numbers come from the manager running the tool (PR for #1027, "Needs the manager").
- 2026-12-30 (#2230, decision 0303): friction trend and layered reflection. Daily: the reflection job first records one line of friction counts (`friction_trend.py record`, history file mode 640) and checks the trend (7 days against the 7 before, rise of 50% and at least 5 more, 14 days of history needed): one secretary item per rising user. Weekly (Sunday 06:00 America/Chicago): `run-periodic-reflection.py weekly` reads the week's daily patterns and proposals and the friction trend. Monthly (day 1) reads the month's weekly findings, yearly (1 January) the year's monthly findings. Same two stages and caps as the daily run, same poster; each proposals.md starts with an "Ideal system" section, then 1 to 3 `## N. TITLE` ideas, each a yes|no card. Not built yet: a daily timer for each worker and reading claude5 and claude6 history from their host.

## User themes (#4994, dl-e5a8c0dc)

What the user keeps repeating, checked against the written rules. RCA: wiki/rca/0239-repeated-user-topics-never-trended.md. Built in the daily run after the retro stage:
1. `collect-user-words.py` gathers 14 days of the user's own text (direct and receptionist chats, the user's comments, pain rows of score-user-messages); quoted lines, fenced blocks and other logins are dropped. The login comes from `ROUTE_OWNER`.
2. `user_themes.py`: a Sonnet call clusters rows into themes (2+ days, or one correction row). Quotes are copied from the rows, never from the model.
3. A second call finds the rule that covers each theme (copies of both CLAUDE.md files, memory, hooks, decisions go in `rules/`) and its date. The code says covered-but-repeated when a row is newer than that date.
4. A separate skeptic call tries to disprove each proposal; a bad reply keeps none.
5. Survivors become manager cards (at most 3 a run, none twice in 7 days). Nothing edits CLAUDE.md or memory.
6. Mondays: a hygiene check (CLAUDE.md over 200 lines, MEMORY.md over 200 lines or 25KB, undated rules, memory notes naming no enforcer).
7. The post gets a table: theme, this week, last week, verdict.
