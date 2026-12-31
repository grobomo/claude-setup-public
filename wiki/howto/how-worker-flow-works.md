# How the worker flow works (#1673)
<!-- Index: How the worker flow works: states, owner, fix tool (#1673, part of #1420) -->

Short map for anyone chasing an idle worker or an alarm. Each claim names the file that says it.

## Who owns worker-to-card
The router, `tools/route-cards-to-workers`, owns it. Its header says an open route is a row in `routes.db`, and each run first checks every open route (header, step 1). The wake timer runs it each tick: `wake-idle-claude.sh`, the block `R=${ROUTE_CMD-...}` (needs `ROUTE_ENABLED=1`). Whether a card may go to a worker is one rule, `held_back()` in `tools/worker_card.py` (`manager` or `blocked` label: no; a fix or rebase run on the assigned worker's own PR passes, a plain card start never does, #4288). The router (`route-cards-to-workers`, calls `worker_card.held_back`) and `tools/route-start` (its header) both call it, so they agree. The board's Now column is a mirror: the router keeps a running card in Now by refreshing its status line (header, step 1).

## The five states
```
 Queued card + free worker
        |  router starts route
        v
 [working]  card in Now, route-N live
   |  PR, FLAG, or stop
   v
 [idle, cards]  startable cards wait
 [idle, none]   nothing startable
 [no card]      route live, card
                not in Now
 [stopped]      STOP-ALL or limit
```
- working: a live `route-N` process whose card is in Now.
- idle with startable cards: alarm `ALL IDLE` (`tools/worker-alarm`, docstring: no worker running, startable cards Queued, after `ALARM_ALLIDLE_MIN` 10).
- idle with none: alarm `NO CARDS` (same docstring: worker free, no startable card in Queued, 5 min).
- no card: a live `route-N` leader whose card N has no `Now` row in `tools/board cards-json` (`find_nocard()` in `tools/reap-worker-orphans`).
- stopped: STOP-ALL set or usage limits high. `worker-alarm` stays silent then (docstring), and the router gives no start until the limit reset (`LIMIT-ONE`, router header).

## Which tool ends each bad state
- Idle with startable cards: the router, next tick, starts the first card the rules allow. If it keeps not doing so, `ALL IDLE` fires and `STATE/router-last.txt` says why ([why-is-worker-idle.md](why-is-worker-idle.md)).
- Idle with none: only new Queued cards end it. `NO CARDS` tells the manager to queue some.
- No card: the reaper's no-card stop, `stop_nocard()` in `tools/reap-worker-orphans`. After `NOCARD_MIN_AGE` (900 s) it calls `tools/route-stop`. It fails open if the board read fails or lists no Now card. The router also stops a route whose card left Now on 2 runs in a row (router header, step 1).
- Lost child processes (not a state, but they fill the host): the reaper's orphan rule. See [reap-worker-orphans.md](reap-worker-orphans.md).
- Anything that stays wrong: `tools/worker-alarm check` prints one line per problem, and `worker-alarm ack WORKER MIN` snoozes it (docstring, Usage).

## Fix tool in one line
Read `router-last.txt`, then `worker-alarm show`, then `reap-worker-orphans --dry-run`. None of the three changes anything.

## Building a feature
Rules for features, plans and PR checks: [feature-development-guidelines.md](feature-development-guidelines.md).
