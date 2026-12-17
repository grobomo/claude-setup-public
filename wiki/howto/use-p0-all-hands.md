# Use P0 all-hands mode (#381)

P0 makes every worker drop its card and work on one card until it is done. Plan: [p0-all-hands.md](../plans/p0-all-hands.md). It replaces Focus (#282).

## Start P0 (in the todo app)

1. Tap **P0** in the header (right of Stop all).
2. The red bar says "Tap the card to make P0". Tap the card (it darkens for about 1 s and does not open). Tap Cancel to back out.
3. The button now reads "P0: #N" and the red bar says "All hands: #N".

Check it worked: the card shows Priority P0, `STATE/P0` exists, and within a router tick the workers on other cards are stopped (their WIP is saved, the cards go back to Queued).

## What happens

First check (#467): if neither the card nor an open `p0-of-N` card has `worker-ok`, P0 is "pending". Nobody is stopped, the router keeps routing normal cards, the red bar says "All hands: #N (waiting for plan)", and the manager gets one urgent item "P0 #N needs a plan + worker-ok". The tick `worker-ok` appears, everything below starts.

- The router stops workers on other cards and hands out only the P0 card and `p0-of-N` cards. Review, fix and green-PR merges keep going.
- A stopped card resumes later from its saved `WORKER/CARD-*` branch.
- The manager gets a `p0` item: it splits the card into sub-issues (labels `worker-ok`, `p0-of-N`, priority P0) and coordinates.
- Auto-split (#556): a worker with nothing to do on the P0 reads it and proposes sub-tasks; the router creates them as `p0-of-N` cards (worker-ok, title ends "(part of #N)"). At most 3 split runs per P0, one at a time. Turn off: `ROUTE_P0_SPLIT=off` in the router's environment.
- P0 v2 (#544): no release. Workers stay on the P0 until it ends; a worker with nothing to do waits as `p0-standby`. Manager steps: [run-a-p0.md](run-a-p0.md).
- No update for 2 h on the card or its sub-issues: the router raises one FLAG on the P0 card.

## End P0

Tap "P0: #N", then confirm **End P0**. The card gets Priority P1, and `STATE/P0` and the release files are removed (the manager moves the card to Verify). Normal routing resumes on the next tick. To move P0 to another card: End, then pick again.

## Safety

- STOP-ALL wins over P0. P0 never starts a run when limits are high.
- A missing `STATE/P0` means exactly the old behaviour. A file that is not JSON with a `card` number is ignored with a warning.
- Only the user or the manager sets P0, never a worker or an automation (#1143). Whoever sets it adds `gsu-failure`, `ci-red-main` or `security-alert` when running workers must stop.

## Known gaps

- #456: the P0 labels are missing (open).
- No tool sets a Priority that already has a value, so a manager "Done" cannot set P1; the app's End P0 does.
- Remote workers are stopped but their WIP is not saved.

## Only the fixed interrupt list stops workers (#1123)

A P0 stops running workers only when the P0 card has one of the labels `gsu-failure`, `ci-red-main` or `security-alert` (#245 phase 6, failure point 2). Any other P0 is still handed out first, but running workers finish their card; nothing is stopped or moved. The router prints "not on the interrupt list". To interrupt, add one of the three labels to the P0 card.
