# 0338: the model sees CI states at the head; pending CI follows #4798 (#4789)
<!-- Index: 0338 Reviewer shows CI states at the head || pending CI is main's #4798 exit 2; no stale fail, no paste ask while CI is green -->
Topics: workers

Status: accepted.

## Context
RCA [0191](../rca/0191-review-misjudges-ci.md) has three cases: (a) pending CI became a final "changes" verdict, (b) a CI fail from an older commit was carried to a head where it passes, (c) a pasted local test run was asked for although CI ran it. Meanwhile #4798 fixed (a) on main.

## Options
(a) this PR first added rc 6 with its own router retry (refused as a second contract); main's #4798 exit 2, `CI wait:` line, `.retry` file and stuck_pr alarm already do it.
(b), (c): (1) a code filter that drops model findings: refused, code that erases a blocking finding weakens a gate. (2) show the model the states read at the head plus one prompt rule; code removes nothing.

## Choice
- (a) keep main's contract; drop this PR's rc 6, `CIPending` and router changes. The manager chose the tested #4798 behavior as the smaller change.
- (b), (c) option 2. The block reuses the one CI read of a guarded PR (no extra call). A red check still makes a "changes" verdict in code, before the model.

## Why
The smaller change, and the gate stays in code: the model only gets facts to not repeat a stale claim. Check names are PR-editable; that limit is in the RCA. Reviewing the reviewer needs the main Claude (decision 0302).
