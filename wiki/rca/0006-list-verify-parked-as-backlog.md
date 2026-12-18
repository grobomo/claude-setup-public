# 0006: todo list showed Verify and Parked as Backlog
<!-- Index: RCA 0006: todo list showed Verify and Parked as Backlog -->

Found: 2026-12-10 CST, by the user (#141: "Lots
of items in backlog").

## Symptom
The todo app's list put 33 cards under "Backlog":
22 in Verify, 8 Parked, 3 real Backlog.

## Cause chain (5 whys)
1. Why "Backlog"? The list labels a card with no
   status "Backlog".
2. Why no status? The list read the status from
   board-snapshot.txt only.
3. Why is that not enough? The snapshot holds only
   the active columns (Now, Next, Waiting). Verify
   and Parked are never in it.
4. Why not seen earlier? Few cards were in Verify
   or Parked when grouping came in (#87); tests used
   only active-column cards.
5. Why was the right data not used? It already
   existed (other_columns(), added for #96 in the
   receptionist), but the list did not know of it.

## Fix
board(full=True) for the list: first the other
columns (Inbox, Verify, Parked, Done; cached 10
min), then the snapshot, which wins. Group order:
Now, Waiting, Next, Inbox, Verify, Backlog, Parked.
The receptionist's "card moved" messages still use
the snapshot only (unchanged behavior).

## Prevention
- Done: tests BG1-BG2 in
  modules/comms-app/tests/test_serve_comms_app.sh.
  Mutations: list without full=True fails BG1;
  Parked first fails BG2.
- Done: lesson "a partial source looks like a
  default value".
