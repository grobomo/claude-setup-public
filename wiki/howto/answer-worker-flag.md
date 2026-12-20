# How to answer a worker flag (#1532)
<!-- Index: Answer a worker flag in one step (#1532) -->

When a worker ends with "FLAG: ...", the router removes worker-ok, adds the manager label and logs the flag in worker-flags.jsonl. The card then waits for the manager.

Answer it in one step:

```
tools/answer-flag N "TEXT"
```

It posts TEXT on card N (like `tools/secretary say`), then, if the flag log has a worker FLAG for N, runs `tools/route-act relabel N` (manager off, worker-ok on), so the next router tick gives the card to a worker again.

It keeps the manager label when N has no flag row (the manager's own card) or the newest row is "FLAG USER" or "DONE ALREADY": only the reply is posted.

Do not answer a flag with plain `secretary say`: the card stays labelled manager and idle workers cannot take it (#1529, P0 #1420).

Check: the tool prints "back to workers (relabel)"; the card shows worker-ok and no manager label.
