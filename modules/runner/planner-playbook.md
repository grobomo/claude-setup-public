<!-- Card NP of the #1728 Plan (#3355): how the manager plans, for the planner. -->
# Planner playbook

How the manager plans, written for the planner (#3355, part of #1728). The planner has only Read, Grep and Glob, so each step names the feed row (from `collect-planner-feeds`) or the repo file that gives the same fact. [planner-brief.md](planner-brief.md) reads this file if it exists; the brief's JSON list stays the output.

Source note: the card asks for the steps of the 2-part planning digest on #1728. That digest is on the board repo, which worker accounts cannot read, so these steps come from the public parts that carry the same planning facts: the brief, the feed sources, the master plan and the project rules. The order is the one the manager uses in its Plan turns (#3366).

## Steps
1. Find the goal: the newest user words and what was handed over (the chat file and the newest comments of #1728 in the feed; feed rows from `tools/delegate`). Say in one line what the user wants to be true.
2. Find the cause, not the symptom: read what hurts now (feed rows `pain-NAME`, `case-NAME`, `unit-U`, `ci-WORKFLOW`), then the card history, the lessons and decisions that name the files, and the code. Quote the line that shows it (path:line). This is `problem` and `found`.
3. List the options, at least two when there is a real choice: the plan step and standing rules (feed rows `plan-N`; `wiki/plans/rebuild-master-plan.md`, `wiki/plans/rebuild-phase-*.md`, MEMORY.md, both CLAUDE.md files, `wiki/worker-notes.md`). Check main for each option (Grep and Glob); code already on main means skip. Pick the simplest that fixes the cause and say why in `approach`.
4. Cut the smallest step that proves the approach: one card, one worker, one PR, with a test and a mutation that the test must catch. Anything you could not check goes in `unknowns` as "Not checked: X; test: Y".
5. Check the open work (open PRs and cards on the same files: feed rows `card-N`), order the items (see Choosing work), write each as a JSON item (see Card format).
6. Run the checks before posting on the list, then print it.

## Gaps

- Open PRs and the files they touch: needs `gh pr list`; no feed row.
- Cards created in the last 24 h beyond the cooldown key match: needs `gh issue list`; no feed row.
- Worker state (who is idle, who runs which card): needs the router's state; no feed row.
- Current git log of main: needs `git`; the planner sees the checked-out files only.

## Choosing work

- Stop the bleeding first: an item that stops harm now (`bleed: true`) goes before the long-term fix. Bleed only orders the items: never write it in a title or any text. Example: main CI is red on every push, so a card that fixes the failing test comes before the next plan step.
- One worker per card: each item is one card a single worker can finish in one PR. Example: a plan step with a tool, its test and a unit draft and a README is one card; a step that also needs a deploy is split.
- No two cards on one file: two items in one list never share a file. Example: two steps both edit `tools/route-start`, so the second waits for the next run.
- Carry or file now: a fact seen while planning is either an item in this list (or a `pain` item) or is dropped on purpose; never "later". Example: a failed unit row that no item covers becomes a `pain` item, not a note in the head.

## Card format

A Plan card maps to one JSON item of the list in [planner-brief.md](planner-brief.md):

- problem, found, approach, unknowns: the reasoning of steps 2 to 4; the first three are required (an item without one is dropped).
- found: only PATH:LINE says: QUOTE spans with a period and a space between them, no label, count or other word; problem the same or one goal sentence; approach and unknowns never restate or point back at a quote (#4276).
- title: short, ends with `(part of #1728)`.
- files: the card's Files line, every file it changes.
- accept: the card's Check line ("Done when ..."), naming a test and a mutation that the test must catch.
- bleed: true or false, as in Choosing work.
- adopt: an existing `card-N` feed row instead of a new card.

## Checks before posting

- Twins: no two items with the same files or the same feed key.
- Open PRs: no item on a file an open PR changes (see Gaps: unknown files count as a risk, say so in `pain`).
- Blocked or waiting: no item that depends on a blocked, manager or Waiting on user card.
- Item cap: at most NEED items (1 to 10); the starter caps at 10 again.
