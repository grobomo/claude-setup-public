# Use P0 all-hands mode (#381)
<!-- Index: Use P0 all-hands mode || pick a card, all workers switch, end it (#381) -->

P0 makes every worker drop its card and work on one card until it is done. Plan: [p0-all-hands.md](../plans/p0-all-hands.md). It replaces Focus (#282).

## Start P0 (in the todo app)

1. Tap **P0** in the header (right of Stop all).
2. The red bar says "Tap the card to make P0". Tap the card (it darkens for about 1 s and does not open). Tap Cancel to back out.
3. The button now reads "P0: #N" and the red bar says "All hands: #N".

Check it worked: the card shows Priority P0, `STATE/P0` exists, and within a router tick the workers on other cards are stopped (their WIP is saved, the cards go back to Queued).

## What happens

First check (#467): if neither the card nor an open `p0-of-N` card is startable (no `manager` or `blocked` label; `worker-ok` is not needed, #1490), P0 is "pending". Nobody is stopped, the router keeps routing normal cards, the red bar says "All hands: #N (waiting for plan)", and the manager gets one urgent item "P0 #N needs a plan + startable cards". The tick a card is startable, everything below starts.

- The router stops workers on other cards and hands out only the P0 card and `p0-of-N` cards. Review, fix and green-PR merges keep going.
- A stopped card resumes later from its saved `WORKER/CARD-*` branch.
- The manager gets a `p0` item: it splits the card into sub-issues (labels `p0-of-N`, priority P0) and coordinates.
- Auto-split (#556): a worker with nothing to do on the P0 reads it and proposes sub-tasks; the router creates them as `p0-of-N` cards (label `p0-of-N`, title ends "(part of #N)"). At most 3 split runs per P0, one at a time. Turn off: `ROUTE_P0_SPLIT=off` in the router's environment.
- P0 v2 (#544): no release. Workers stay on the P0 until it ends; a worker with nothing to do waits as `p0-standby`. Manager steps: [run-a-p0.md](run-a-p0.md).
- Conflict rebases (#1498, [0126](../decisions/0126-p0-standby-rebases.md)): a worker in `p0-standby` still rebases its own conflicting PR, so approved PRs can merge. A startable P0 card always wins; red-check fixes stay held until the P0 ends.
- Unrouted conflicts (#1649, [0145](../decisions/0145-p0-standby-adopts-unrouted-conflicts.md)): an approved, conflicting PR whose card is Queued with worker-ok and has no route row is adopted by its own worker in `p0-standby`: one rebase-only fix run, route row added, oldest PR first. Log: "adopt under P0: conflict rebase only (#1649)".
- No update for 2 h on the card or its sub-issues: the router raises one FLAG on the P0 card.

## End P0

Tap "P0: #N", then confirm **End P0**. The card gets Priority P1, and `STATE/P0` and the release files are removed (the manager moves the card to Verify). Normal routing resumes on the next tick. To move P0 to another card: End, then pick again.

## Safety

- STOP-ALL wins over P0. P0 never starts a run when limits are high.
- A missing `STATE/P0` means exactly the old behaviour. A file that is not JSON with a `card` number is ignored with a warning.
- Only the user or the manager sets P0, never a worker or an automation (#1143). Every P0 stops all running workers, whatever its labels ([0110](../decisions/0110-every-p0-stops-all-workers.md)); a P0 with no startable card is still pending and stops nobody (#467).

## Known gaps

- No tool sets a Priority that already has a value, so a manager "Done" cannot set P1; the app's End P0 does.
