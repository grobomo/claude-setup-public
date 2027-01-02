# RCA: the delegate filer clock filed P0-part cards with no route label (#4892)
<!-- Index: RCA: delegate filer clock no route label || fixed in #4892, part of #1728 -->

Found: 2027-01-01 12:19 CST by the manager. Part of #1728. Same class as the p0_step user-key filer (#4561).

## Symptom
Cards #4873, #4874, #4877 (titles "(part of #1728)", filed 11:59-12:05 CST) got only by-claude at creation; split cards #4883, #4884 and #4871 got p0-of-1728. 23 of the last 24 worker starts (09:51-12:13 CST) were p0-of-1728 cards, so the unlabelled ones waited with no route while the P0 ran. #4874 is the claude6 idle fix (fleet busy 49%). Stopgap 12:19 CST: the manager added p0-of-1728 by hand.

## 5 whys
1. Why did no worker start them? While a P0 runs the router routes only the P0 card and p0-of-N cards; the three had neither.
2. Why no label? tools/file-delegate-cards (#4864) calls `board add` with no `--label`; it had no route rule at all.
3. Why did the #4561 fix not reach it? #4561 put the rule (p0_label) inside modules/runner/p0_step.py, a private function of one filer; the clock filer is a separate tool, written later (#4834), and nobody searched for other `board add` callers.
4. Why did nothing catch it? Each filer's test checks its own output; no test asks "every filer labels a P0 card", and the RCA for #4561 listed no "other filers" check.
5. Why did the system allow it? Route labelling was a per-filer chore, not one shared function with one test.

## Options
Reddit: not asked (internal state). A: copy p0_label into file-delegate-cards (a third copy later). B: one shared helper, tools/filer_route_label.py, both filers call it (chosen). C: make `board add` add the label itself (hides the rule in a tool every caller shares, and it cannot see the card's parent labels cheaply).

## Fix
- tools/filer_route_label.py: route_label(text, labels_of) returns p0-of-N while STATE_DIR/P0 names N and the text says "(part of #N)" or "(part of #M)" with M already p0-of-N; else None (no label; p0_step falls back to worker-ok).
- file-delegate-cards passes it as `--label`, using the one cards-json read it already makes; p0_step.p0_label calls it too.
- tests/test_filer_route_label.sh covers both filers; a mutation dropping the call is caught.

## Not done here
Labelling the open Queued filer cards that lack it (card step 3) needs the private board, which a worker cannot read; it is a one-off for the manager, already done by hand at 12:19 CST.

## System that prevents it
Enforced by: tests/test_filer_route_label.sh
Proof signal: open Queued filer cards naming the P0 card without p0-of-N, 24 h after merge: 0
Check: bash tests/test_filer_route_label.sh
