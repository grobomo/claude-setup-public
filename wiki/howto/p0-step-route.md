<!-- Index: P0 step route: how step keys reach standby workers -->
# P0 step route: how step keys reach standby workers (#3632)

Topics: workers

Decision: 0249 (planner supply past one draft). Code: `modules/runner/p0_step.py` (the picker) and `p0_step_key` in `tools/route-start` (the caller).

## What it does and when it runs
Under a P0 (all workers want cards) one planner draft is too slow. So `route-start --split CARD MAX` (split runs only, nothing else calls it) asks `p0_step.py pick` for up to N free `delegate` step keys for that worker and puts each in the split prompt ("Your step key: KEY", with its Request text). N = MAX (the router's k, already capped by `ROUTE_CARD_CAP`), at least 1; `P0_STEP_KEYS_MAX` is an optional lower cap (#3787, #4523). Keys held for an open card or PR (#4247) are not handed out. One key gives the old one-card line; two or more give a "Your step keys" header and one line per key. Each key gets its own claim row. Each standby worker gets a different key, so no two workers file a card for the same step.

A key is free when it is a delegate row of the planner feed and:
- no claim younger than the lease holds it,
- no other feed row (title or fact) names it,
- the newest 300 commit subjects of origin/main do not name it,
- no posted row of the ticks file holds it.

## Env names
- `P0_STEP_FEED`: the planner feed (JSON lines). Default in route-start: the file named in `STATE_DIR/planner-feed.path`, else `planner-feed.jsonl` in `PLANNER_STATE_DIR` (default `~/.local/state/planner-run`).
- `P0_STEP_CLAIMS`: the claims file. Default: `p0-step-claims.jsonl` in `PLANNER_STATE_DIR`.
- `P0_STEP_TICKS`: the planner ticks file. Default: `planner-ticks.jsonl` in `PLANNER_STATE_DIR`.
- `P0_STEP_KEYS_MAX`: optional lower cap on the keys one split run claims (#3787, #4523). Unset or a bad value: no cap, N = MAX.
- `P0_STEP_LEASE_S`: seconds a claim holds its key. Default 3600. A bad value falls back to 3600.

## Read the claims file
One JSON object per line: key, worker, t (epoch seconds when claimed).

```
{"key": "dl-k1", "worker": "w1",
 "t": 1790000000}
```

A key is claimed when a line has it and now minus t is under the lease. An older line is expired: the next pick drops it, so a key is never in the file twice. A key with no line (or an expired one) is free, unless the feed, ticks or main log rule it out as above. Look with:

```
D=~/.local/state/planner-run
cat $D/p0-step-claims.jsonl
date +%s
```

## Priority user keys go first
`tools/delegate --priority user "TEXT"` marks the row `"priority": "user"`; collect-planner-feeds carries it into the feed row, and `p0_step.py pick` hands out free priority user keys before all others (#3868). Keys go in three stable bands, each in feed order: user keys, then supply keys (title or fact names p0-support:, start-planner-run, p0_step.py, route-cards-to-workers, route-start or check-claims; #4578, decision 0322), then the rest. Check: `python3 -I tests/runner/test_p0_step_priority.py` and `python3 -I tests/runner/test_p0_step_supply_first.py`.

A user key at the claim limit or over 12 h old with no card gets one Queued card "KEY: request" from the clock job `p0-file-cards` (`p0_step.py file-cards`, outside `pick`; #4488, #4624), so a worker takes it (#4561). More: [modules/runner README](../../modules/runner/README.md).

## No feed, no free key: fail open
No feed file, no free key, a picker error or a timeout gives no key line. The split runs as before. Run by hand with no feed and claims, `p0_step.py` exits 2; with no free key it prints nothing and exits 0.

## Check: one key per worker, none twice
```
bash tests/test_planner_supply_no*.sh
bash tests/test_route_start_p0*.sh
```
The first checks the picker: three workers get three different keys, a second round gets other keys, no key is twice in the claims file, keys named in titles or already posted are skipped, an old claim frees up, and parallel runs do not repeat. The second checks route-start: two split runs name two different keys, and with all keys claimed or no feed the split runs without a key line.

Undo: delete the page

## Back-off and meter (#4523)
A split that ends with a free step key does not wait for `ROUTE_SPLIT_FLOOR_S`: the next tick may split again. The floor (900 s) and `ROUTE_SPLIT_BACKOFF_S` stay when no key is free and when the Plan read failed. The LOW-SUPPLY alarm line ends with "free step keys N, split cards last hour M" ("?" when unreadable).
