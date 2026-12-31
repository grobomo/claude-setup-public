# RCA: user-key cards were filed with no routing label, so no worker started them (#4561)
<!-- Index: RCA: user-key cards filed unlabeled || fixed in #4561, part of #1728 -->

Found: 2026-12-31, planner draft dl-cbe712ed. Part of #1728. Follows RCA user-key-filer-blind (#4488).

## Symptom
Read from the code at main before #4561, not from a live run:
- file_user_cards in modules/runner/p0_step.py ran `board add Queued TITLE -F FILE` with no `--label`, so each card had neither worker-ok nor p0-of-N.
- Under a P0 the router routes only cards labeled p0-of-N (tools/route-cards-to-workers, p0_unlabeled and the routing filter near line 1405). A card with no label waits until the manager labels it by hand.

## 5 whys
1. Why did a user-key card not start? It had no routing label.
2. Why no label? The filer (#4447) copied the plain `board add` call; `--label` is optional in tools/board.
3. Why was it optional to the filer? Its job was framed as "a card exists" (stop the hold losing the request), not "a worker can start it".
4. Why did no test catch it? The test checked only that one `add Queued dl-...` call ran per key, never the arguments a router needs.
5. Why did the system let it happen? No check ties "a system files a card" to "the router can route it"; the router's own warning (p0_unlabeled) needs a #N in the title, which these cards lack.

## Fix
- The filer passes `--label p0-of-N` while the P0 file (STATE_DIR/P0, as read_p0 reads it) names card N, else `--label worker-ok`.
- The same file-cards run labels the filer's open cards that have neither label (matched by the fixed body text), one gh edit and one log line each; a labeled card is skipped, so a second run does nothing.
- The test checks both labels and the relabel; a mutation that drops `--label` fails it.

## Left out
Part c of dl-cbe712ed (a router line that reports any unroutable Queued card) stays out to keep this change off the router. Unchecked: whether worker-ok alone lets the router start such a card with no P0 active (by #830 any Queued card routes unless labeled manager).
