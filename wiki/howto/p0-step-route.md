<!-- Index: P0 step route: how step keys reach standby workers -->
# P0 step route: how step keys reach standby workers (#3632)

Topics: workers

Decision: 0249 (planner supply past one draft). Code: `modules/runner/p0_step.py` (the picker) and `p0_step_key` in `tools/route-start` (the caller).

## What it does and when it runs
Under a P0 (all workers want cards) one planner draft is too slow. So `route-start --split CARD MAX` (split runs only, nothing else calls it) asks `p0_step.py pick` for up to N free `delegate` step keys for that worker and puts each in the split prompt ("Your step key: KEY", with its Request text). N = min(MAX, `P0_STEP_KEYS_MAX`, default 3), at least 1 (#3787). One key gives the old one-card line; two or more give a "Your step keys" header and one line per key. Each key gets its own claim row. Each standby worker gets a different key, so no two workers file a card for the same step.

A key is free when it is a delegate row of the planner feed and:
- no claim younger than the lease holds it,
- no other feed row (title or fact) names it,
- the newest 300 commit subjects of origin/main do not name it,
- no posted row of the ticks file holds it,
- it is not held: a user-priority key claimed `P0_STEP_MAX_CLAIMS` times with no post is held out of supply (one "user-flag" row in `CLAIMS.retired`, RETIRED-KEY; it needs a card) until a card, commit or post names it, or `reset` (#4293); a key whose split skipped it for open cards that change the same files is held while any of them is open (`hold`, `CLAIMS.holds`; the claim is given back, #4247).

One split run never gets two keys that name the same repo file; the later key keeps its count and waits (#4309).

## Env names
- `P0_STEP_FEED`: the planner feed (JSON lines). Default in route-start: the file named in `STATE_DIR/planner-feed.path`, else `planner-feed.jsonl` in `PLANNER_STATE_DIR` (default `~/.local/state/planner-run`).
- `P0_STEP_CLAIMS`: the claims file. Default: `p0-step-claims.jsonl` in `PLANNER_STATE_DIR`.
- `P0_STEP_TICKS`: the planner ticks file. Default: `planner-ticks.jsonl` in `PLANNER_STATE_DIR`.
- `P0_STEP_KEYS_MAX`: most keys one split run claims (#3787). Default 3. A bad value counts as 3.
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
`tools/delegate --priority user "TEXT"` marks the row `"priority": "user"`; collect-planner-feeds carries it into the feed row, and `p0_step.py pick` hands out free priority user keys before all others. Without one, keys go in feed order as before (#3868). Check: `python3 -I tests/runner/test_p0_step_priority.py`.

## No feed, no free key: fail open
No feed file, no free key, a picker error or a timeout gives no key line. The split runs as before. Run by hand with no feed and claims, `p0_step.py` exits 2; with no free key it prints nothing and exits 0.

## Check: one key per worker, none twice
```
bash tests/test_planner_supply_no*.sh
bash tests/test_route_start_p0*.sh
```
The first checks the picker: three workers get three different keys, a second round gets other keys, no key is twice in the claims file, keys named in titles or already posted are skipped, an old claim frees up, and parallel runs do not repeat. The second checks route-start: two split runs name two different keys, and with all keys claimed or no feed the split runs without a key line.

Undo: delete the page
