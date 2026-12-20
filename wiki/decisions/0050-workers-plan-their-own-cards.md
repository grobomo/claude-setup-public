# 0050: workers plan their own cards
<!-- Index: 0050: workers plan their own cards (#275) || accepted, supersedes the 0048 start gate -->

Status: accepted 2026-12-13. Supersedes the start gate in [0048](0048-l1-dispatches-worker-cards.md) (route-start needing a manager Plan or an L1 Brief). L1 still triages and may write a Brief; a Brief is now help, not a gate. Plan: [worker-autonomy.md](../plans/worker-autonomy.md).

## Context
The user, #275 (2026-12-13): workers must be "as empowered and intelligent and autonomous" as the manager, "not scripts that only follow a tightly structured workflow"; free to make mistakes, learn from corrections, and raise flags when stuck. A labelled card still could not start without a Plan or Brief, so workers waited on the manager or L1.

## Options
1. Keep the Plan/Brief gate, write them faster. Still a bottleneck; the user asked twice (#264, #275) to remove manager bottlenecks.
2. Drop the gate: the worker writes its own plan at the top of the PR body. Keep the guards that protect something.
3. Drop the gate and the deny check too. Sends sudo/secret cards to a worker.

## Choice
Option 2.

## Why
- The Plan/Brief gate protects nothing. The real guards stay: the worker's own Linux user (no sudo), the deny check in tools/worker_card.py (card text plus any Plan/Brief, at label and at start, with or without a plan), the DATA fence in the prompt, and the PR gate (CI plus manager review; workers never merge).
- A wrong plan costs one worker run and a review comment, not damage; the correction goes in [worker-notes.md](../worker-notes.md), which the prompt tells workers to read first.
- A blocked worker ends with "FLAG:" and the router hands it to the manager (shipped first, so no worker dies silently).
- dispatch-queued-cards no longer sends labelled cards to L1: they no longer need a Brief.

## Tests
tests/test_route_adapters.sh S3, S4, S4b, S23, S24 (no plan -> starts, "write your own", "## Plan" in the PR body), S26c (deny word only in a Brief -> refused), S26b (no plan, deny check still runs). tests/test_dispatch_queued_cards.sh Q19-Q20. Mutants: restore the die, drop the no-plan note, skip the deny check with no plan, drop the label filter: all caught.
