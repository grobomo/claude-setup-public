# How to answer a worker flag (#1532)
<!-- Index: Answer a worker flag in one step (#1532) -->

When a worker ends with "FLAG: ...", the router removes worker-ok, adds the manager label and logs the flag in worker-flags.jsonl. The card then waits for the manager.

Answer it in one step:

```
tools/answer-flag N "TEXT"
```

It posts TEXT on card N (like `tools/secretary say`), then, if the flag log has a worker FLAG for N, runs `tools/route-act relabel N` (manager off, worker-ok on), so the next router tick gives the card to a worker again.

It keeps the manager label when N has no flag row (the manager's own card) or the newest row is "FLAG USER" or "DONE ALREADY": only the reply is posted.

To answer a worker FLAG but keep the card with the manager, use `tools/answer-flag N --keep "TEXT"` (#3740): it posts the reply and the answer row, prints "keeps manager (--keep)" and does no relabel. Not with `--done` (exit 2).

Do not answer a flag with plain `secretary say`: the card stays labelled manager and idle workers cannot take it (#1529, P0 #1420).

Check: the tool prints "back to workers (relabel)"; the card shows worker-ok and no manager label.

## The work is already met: --done (#2179)

When the flag is answered by "nothing to build" (the card is re-scoped, or already done), do NOT relabel: a worker would pick it up and flag again (card 2160: three flags, about 10 min each). Close it instead:

```
tools/answer-flag N --done "WHY
Evidence: OWNER/REPO#M" --test FILE
```

It posts the answer, then runs `board verify N` with the steps in FILE. The card goes to Verify; no worker gets it. The reason needs an "Evidence:" line (the claim gate, #1607).

Safety nets (#2179):
- A plain answer starts "Answer to your FLAG:". route-start puts the newest one in the next worker's brief, inside the DATA fence, with "do not flag the same thing again". Fix and wake runs get it too, as its own fenced DATA block (#4716, RCA 0172).
- Two workers flag the same "can't do" and nobody answered: the router stops handing the card out (manager label) and raises ONE secretary item. An answer (any `answer-flag`) resets the count.
