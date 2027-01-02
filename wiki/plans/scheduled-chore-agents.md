# Plan: recurring manager chores run as scheduled agents (#4734, part of #1728)
<!-- Index: Plan: recurring manager chores as scheduled agents (#4734) || inventory by kind, one claude -p job each, health line, Hand work 24h down; draft -->

Status: draft; card 1 (tools/chore-agent skeleton, #4833) built; card 2 (deep GitHub review kind, #4839) built: tools/chore-kinds/deep-github-review, not yet on a timer. Source: the user on 2026-12-31 20:06 CST: recurring chores run as their own agents; the manager only checks that they run and stay aligned. Draft key dl-8c384ae2. RCA: [0174](../rca/0174-manager-ran-chore-item-by-hand.md). Builds on [manager-duties](manager-duties.md), [3957-workers-never-wait-on-manager](3957-workers-never-wait-on-manager.md), [count-manager-hand-chores](../howto/count-manager-hand-chores.md).

## How I read the card
The manager spends its tool calls on chores that repeat: each arrives as a secretary item or a manager-labelled card with a list of steps. `tools/count-hand-chores` measures it ("Hand work 24h"). The fix is not more tools for the manager; it is that a chore has an owner that is not the manager: one scheduled `claude -p` job per kind, with its own gates, that ends in a one-line result. The manager reads health, not steps.

## (1) Inventory (as of 2026-12-31, read from the code)
"Asks the manager" = the text or label that today makes the manager do it by hand. Sources are the producer of the item. A kind marked "has tool" already has a script for the mechanical part; the agent adds the judgement part.

| Kind | Where it comes from (source file) | Asks the manager to | Has tool |
|---|---|---|---|
| deep GitHub review (secretary kind `review`, accepted apart from LOCAL_KINDS at tools/secretary:1435) | `review_due` in tools/secretary; timer modules/clock/user-jobs.d/github-review | read GitHub (PRs, issues, CI) and post findings, 6-hourly | tools/github-review-report |
| deep module review (release) | tools/run-deep-review, tools/run-deep-review-agent | none (already a fresh agent; files cards) | yes, reference model |
| wiki review | tools/list-wiki-review-pages.py, tools/local-tests.d/wiki-review-1288.conf | review the pages picked nightly | picker only |
| RCA review | tools/run-rca-review, tools/run-rca-review-agent | read a new RCA page | yes |
| manager admin (secretary kinds gsu-fail, alert, p0, desk-urgent, role, brief; also sketch and chat, which are user talk and stay with the manager) | LOCAL_KINDS in tools/secretary; `add-local` callers such as tools/route-cards-to-workers (alert, p0); deploy-main asks reach the manager as cards, not items | run the listed steps, relabel, answer | partly |
| QA notes due | `qa_due` in tools/board; tools/write-qa-notes, run hourly by modules/clock/user-jobs.d/qa-notes | only the notes the tool cannot write (judgement, odd cards); the routine note is already automatic | yes, already a timer: the agent here covers the rest |
| refused DONE ALREADY recheck | tools/route-cards-to-workers, tools/route-act, tools/retest-refused-done | look at a card whose claim evidence was refused | yes (health cards only) |
| worker FLAG reads | worker-flags.jsonl; tools/answer-flag, tools/journal-flag-waits, tools/flag_retry.py | read the FLAG, answer, relabel | retry of transient only |
| waiting manager steps | "## Needs the manager" in a PR body, read by tools/route-merge-green-prs and tools/route-start (sweep opens a manager card) | do the step list | no |
| proposed decisions | decision records "Status: proposed"; tools/accept-merged-decisions | accept or amend | flip on merge only |
| PR re-review, repeat alarm, merge-sweep-stuck, stalled-delegate refile, done-already close | playbooks in wiki/howto/manager-chores/ (tools/write-chore-playbooks) | the named hand chore | no |
| protected-path PRs, new user visions, repairing automation | wiki/plans/manager-duties.md target list | stay with the manager, by design | n/a |

Inventory test (card 1): a map file `tools/chore-kinds.map` says which `count-hand-chores` bucket (pr-review, items, qa-notes, ...) and which secretary kind each table row covers; the test fails when a secretary kind in LOCAL_KINDS or a playbook in wiki/howto/manager-chores has no row. The buckets are regexes over tool calls, not chore kinds, so they are only the weekly proof signal, not the test key.

## (2) Design: one job per kind
Each kind gets `tools/chore-agent KIND` (one script, a table of kinds), run by a clock user job (timer) or by the secretary when an item of that kind appears (event). The job:
1. Takes a lock and a cap (one run per kind at a time; at most N runs a day; token cap per run).
2. Reads its input itself with read-only tools (`--tools Read,Grep,Glob` plus one allow-listed wrapper per action, like run-deep-review-agent).
3. Acts only through the existing gated tools (secretary say/done, answer-flag, route-act, board). No new write path; a protected path (decision 0068: the manager merges these after a gsu run), a secret, sudo or a gsu step is never done by the agent: it ends "needs manager" with the reason.
4. Closes its item with one line: `ok WHAT` or `failed WHY`. Failure leaves the item open and raises one alert (not one per try).
The prompt and gates per kind live in `modules/chore-agents/KIND.md`, reviewed like code.

Model: sonnet for reads and notes; a chore that edits a wiki or code opens a PR by the worker path instead (workers already do that with all gates).

## (3) What the secretary hands over
Only a one-line result or a failure. Today `items` has no owner column and `next_item` cannot skip a kind (tools/secretary:364, :1480). Card 1 adds a status `chore` (or an owner column) and makes `next` skip it; the chore agent reads and closes those items. That edits tools/secretary, a protected path, so that card is reviewed by the manager and is not self-merged. `check-item-text-no-hand-work` (#4683) only matches phrases like "by hand" and "take it over" in `add-local` strings of the scanned python files; it does not cover REVIEW_TEXT (a step list in tools/secretary), which is the gap.

## (4) Health line per agent in SESSION FACTS
Each run writes `~/.local/state/claude-setup/chore-agents/KIND.json` (last run, ok or failed, tokens, runs today). `show-session-facts.sh` prints one line per kind next to the existing "Hand work 24h" line, e.g. `Chore agent qa-notes: ok 20:10, 1.4k tok, 3 runs today`. Each kind has its own interval in the chore table; a file older than twice that prints `STALE` (the hand-chores fact uses a fixed 36 h, show-session-facts.sh:72). The health file is written by `tools/chore-agent` itself at the end of each run, so a dead timer is the stale case. A failed agent raises one alert through the existing alert path; that item is the only manager-visible cost, and it is deduplicated per kind. This is the manager's only view.

## (5) Proof signal
`Hand work 24h` (tools/count-hand-chores --fact, daily at 06:00) falls week over week. Target: the hand-work share of the manager's tool calls for moved kinds under 10 percent. Baseline 2026-12-28..30: 11063 manager tool calls in all (2935 other-bash, wiki/lessons/4580-count-chores-before-automating.md); the fact counts all calls, so compare calls per kind bucket, not the total alone. Read the fact weekly; a kind that moves but does not lower its row is not done.

## Gate: refuse manager hand work on a chore (RCA 0174)
A PreToolUse check next to the hand-work guard (decision 0327, tools/ensure-manager-hand-work-guard keeps it installed): the hook needs to know the manager's current item: `secretary next` already marks an item `given`, so the hook reads the given item's kind from the queue (read only) and, for a chore kind with an agent, refuses a tool call that is the chore's own work (reading its inputs, posting its result) is refused with "a chore agent owns this: run tools/chore-agent KIND". Until the agent exists for a kind, the gate only nudges (nudge-manager-hand-work.py), so the manager is never blocked with no path.

## Cards (worker-ok, in order)
Order: after the compaction-loop fixes (no card for them was found in the wiki at writing; the order rule is the user's) (they fix the manager session these chores run in; agents that start a `claude -p` with SESSION FACTS must not loop on compaction). Then:
1. `tools/chore-agent` skeleton, lock, cap, result file, health line in show-session-facts.sh, inventory test. One kind: the refused DONE ALREADY recheck (tool exists, read-only start, not yet automatic; QA notes is already a timer).
2. deep GitHub review (biggest single chore, read-only).
3. refused DONE ALREADY recheck and worker-flag reads (widen retest-refused-done; answer only transient flags, rest go to the manager with a diagnosis).
4. wiki review and proposed decisions.
5. waiting manager steps: the agent runs only steps with a scripted form; sudo and secrets stay the user's. After a step runs, the agent keeps its output in a file and closes the card with `board close-step N --evidence FILE PROOF` (#4890, RCA 0225): one proof line, Verify, no ask; qa-close closes it.
6. The gate (above), once two kinds have agents. Built (#5403): modules/claude/manager-hand-work-guard/deny-chore-hand-work.py; only the secretary kind `review` is mapped so far (the other agent kind, refused-done, has no secretary item), a new kind adds a row to its MAP.
Each card is one reviewable PR with a test and a mutation.

## Risks
- An agent that acts wrongly at scale: read-only inputs, gated write tools, daily cap, one-line result the manager can audit.
- Token cost: cap per run and per day; the usage-pace `triage` mode stops optional agents.
- Agents that drift from what the manager wants ("stay aligned"): prompts are files in the repo; the weekly check reads the results lines, not the steps.

## Review by a fresh subagent
Done 2026-12-31 by a fresh read-only subagent; it found 9 defects and all are folded in above:
1. QA notes already run hourly (clock job qa-notes): row and pilot changed.
2. The inventory test could not key on count-hand-chores buckets: a kind map file added.
3. Decision 0068 cited the wrong way round: now described as in the record.
4. No owner column in `items`, `next` cannot skip a kind, and tools/secretary is protected: stated, card 1 is manager-reviewed.
5. The #4683 check was overstated: what it matches and the REVIEW_TEXT gap are stated.
6. The 11063 baseline is all manager calls, not hand work: corrected here and in the RCA.
7. Inventory rows mixed source and trigger (deploy-main, sketch, chat, review): fixed.
8. Health line intervals, writer and alert cost: specified.
9. Gate needs the current item: read from the given item in the queue.
