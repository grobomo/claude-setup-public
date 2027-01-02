# RCA: the After: gate held two cards on PRs that waited for them (#4900)
<!-- Index: RCA: overlap gate cycle block || fixed in #4900, part of #1728 -->
Topics: workers board-and-github

Found: planner draft dl-9b28a95a, dl-f344a53e. Part of #1728.

## Symptom
- #4883 held by "Blocked: After: PR 4073 ... PR 4288" for hours while PR 4255 sat at "self-review: needs-main-review", the state #4883 automates (from the card text; not re-read live).
- #4847 "Take over PR 4270" held by "After: PR 4164, PR 4270": a takeover waiting on the very PR it takes over. No card or alert for 2.5 h.

## 5 whys
1. Why blocked? tools/unblock-cards after_pass blocks any Queued card whose After: refs are open, and unblock lifts only when all are done.
2. Why did the refs stay open? PR 4270 is closed only by the takeover; PR 4255 waits for the feature #4883 builds.
3. Why did the gate block them? It treats every After: ref as independent of the card; it has no wait-for check.
4. Why was the ref written? The split filer adds "After: PR N" for a file overlap (#1593) without asking whether PR N already depends on the card.
5. Why no alert? The block looks normal (label plus comment); nothing compares how long a block has lasted with whether its PRs move.

## Fix
Decision 0346: unblock-cards drops a PR from an After: hold when it cannot clear before the card (takeover target, or PR body says it waits on this card). Tests: tests/test_overlap_gate_cycle.sh.

## Still open
A PR stuck for another reason (case A's needs-main-review with no word about the card) is not detected. Option for a later card: a router note naming an After: PR not updated for 2 h.

## System that prevents it
Enforced by: tests/test_overlap_gate_cycle.sh
Proof signal: After: cards blocked more than 2 h on a PR that waits on them: 0
Check: bash tests/test_overlap_gate_cycle.sh
