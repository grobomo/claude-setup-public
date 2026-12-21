# sync: hub task state to tools/board (#1809)
<!-- Index: modules/sync README || interim board sync shim, Phase 5 step 15 -->

`shim.py` follows `GET /events` and runs `tools/board move CARD COLUMN` once per task-state change (Queued, Now, Verify, Done). Nothing else. Phase 6 replaces it.

First run (needs a hub socket): `python3 -I modules/sync/shim.py --socket SOCK --once`.

- Acts only when pair `builds` is new (`tools/cutover is-new builds`).
- Card = `payload.card` of the hub task. Mapping: created/released Queued, claimed Now, completed Done (Verify if `payload.verify` is true).
- State file `sync-shim.json` (in the cutover state dir): last event id and `moves` (card -> column). Replays and repeat columns are skipped; the board follower reads `moves` to ignore these moves.
- Gotcha: `tools/board move` refuses Now (use `tools/doing`, #219). That call fails, is logged and not recorded.
- Test: `python3 -I tests/sync/test_shim.py`.
