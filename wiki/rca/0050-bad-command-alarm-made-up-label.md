# 0050: the router's bad-command alarm used a label that does not exist
<!-- Index: RCA 0050: bad-command alarm used --label P0, no such label || card never filed; now --manager, warning shows rc first (#4102) -->
Topics: workers board-and-github testing

Found: 2026-12-29, planner draft dl-6f8436cb, card #4102 (part of #1728).

## Symptom
The router (tools/route-cards-to-workers, bad_command(), added in #4036 / PR 3644) is meant to file a card when a remote worker-ctl answers "bad command". It ran `tools/board add Queued TITLE BODY --label P0`. The board repo has no label P0, so `gh issue create` failed 10 times and no card reached the board. The warning cut the error to 160 chars, and that was all body text, so rc and gh's stderr were hidden. Effect: the host with the old worker-ctl stayed old, and remote runs started without EFFORT.

## Cause chain
1. Why no card? gh refuses an issue create with a label the repo lacks.
2. Why a label that is not there? The author took "P0" for a label. tools/board only makes p0-of-N, pin-of-N, this-host and manager (ensure_label calls in cmd_add); P0 mode itself is the file STATE/P0 (decision 0254 and wiki/plans/p0-all-hands.md), which the router and the comms app read. No label reads P0.
3. Why did review and the test pass? tests/test_remote_start_caps.sh used a fake board that only logged its arguments, and it asserted the made-up flag (`--label P0`). The fake accepted anything, so the test checked the call the author wrote, not that the board could do it.
4. Why was it not seen at run time? The warning printed `str(e)[:160]`, and run() builds the message as "CMD ARGS...: rc=N tail", so the body filled the 160 chars and the useful end was cut. Four more warnings had the same shape.

## Choice
- The alarm uses `--manager`: tools/board then makes the label manager (ensure_label) and the router never hands the card to a worker (#830). That is what "needs the manager" means; P0 routing is a file, so no label would have triggered it anyway.
- run() keeps its message and also sets `e.short`: "rc=N STDERR-TAIL (command verb)". warn_text(e) cuts that; the five `[:160]` warnings use it.
- tests/test_router_bad_command_label.sh runs the REAL tools/board against a fake gh that refuses a label `gh label create` has not made. Mutations: put `--label P0` back (B2, B3 and B4 fail); drop e.short (B5, B6 fail).
- tests/test_remote_start_caps.sh no longer asserts the P0 flag.
- The old worker-ctl on the remote host needs the fleet deploy (remote_workers): filed in wiki/queue/deploy-requests.json, waits in Pending approval.

## Rule
A fake that accepts every argument cannot find a bad argument. When code calls a tool with a flag or label, the fake must refuse what the real service refuses, or the test must run the real tool against a strict fake of the service behind it.
