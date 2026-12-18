# Lesson: a per-worker routing rule needs the worker as an input, so put it beside held_back() as its own function, not inside it (#1210)

`held_back(names)` answers "is this card for workers at all"; it has no worker argument. The `deploy` rule (#1210) depends on WHICH worker asks, so it became `worker_card.not_for(names, worker)`, called by both the router offer (`may()`) and route-start. Ordering ("deploy cards first for DEPLOY_WORKER") is a separate pure function, `deploy_first()`, so the rule and the order can be tested apart.

Check: `bash tests/test_route_start_agree.sh` (A6-A8) and the DW tests in `tests/lib/route-parts/part5.sh`.
