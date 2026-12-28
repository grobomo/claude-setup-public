<!-- Card NP of the #1728 Plan (#3355): how the manager plans, for the planner. -->
# Planner playbook

How the manager plans, written for the planner (#3355, part of #1728). The planner has only Read, Grep and Glob, so each step names the feed row (from `collect-planner-feeds`) or the repo file that gives the same fact. [planner-brief.md](planner-brief.md) reads this file if it exists; the brief's JSON list stays the output.

Source note: the card asks for the steps of the 2-part planning digest on #1728. That digest is on the board repo, which worker accounts cannot read, so these steps come from the public parts that carry the same planning facts: the brief, the feed sources, the master plan and the project rules. The order is the one the manager uses in its Plan turns (#3366).

## Steps
1. Read the newest user words and what was handed over. The chat file named in the feed and the newest comments of #1728 in the feed; feed rows from `tools/delegate` (STATE_DIR/delegate.jsonl). Then read what hurts now: feed rows `pain-NAME` and `case-NAME` (pain detectors), `unit-U` (units failed in the last 24 h, with a count), `ci-WORKFLOW` (failed main CI on the newest commit).
2. Check main for each candidate step: Grep and Glob the files the step names; code already on main means skip the step. Quote the line you found.
3. Read the plan step and the standing rules. Feed rows `plan-N` (kind plan); file `wiki/plans/rebuild-master-plan.md` and `wiki/plans/rebuild-phase-*.md`. Rules: MEMORY.md, both CLAUDE.md files, `wiki/worker-notes.md`, the lessons and decisions indexes.
4. Read the open work. Open PRs and the files they touch (see Gaps: no feed row), then cards on the same files: feed rows `card-N`, the open Queued cards outside the P0 (blocked, manager, Waiting on user, Pending approval and Verify cards are already dropped).
5. Pick and order the items (see Choosing work), then write each as a JSON item (see Card format).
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
