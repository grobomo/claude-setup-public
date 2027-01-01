# Evidence watch: verify a card when its condition happens (#825)
<!-- Index: Evidence watch: verify a card when its condition happens (#825) -->

For a Verify test that needs a rare condition (server busy, RAM high, a worker paused). Decision: [decisions/0086-evidence-watch.md](../decisions/0086-evidence-watch.md).

## Register
```
W=tools/watch-verify
$W add 797 --when 'load>4' --for 24h
$W add 800 --when 'ram>90%'
$W add 801 --when 'worker-paused x'
R='router-reason local busy'
$W add 802 --when "$R"
$W list
$W cancel 797
```
`--for` takes 30m, 24h, 2d (default 24h). A second live watch with the same card and condition is refused.

- `load>X`: 1-minute load average above X.
- `ram>X%`: used memory (1 - MemAvailable / MemTotal) above X percent.
- `worker-paused NAME`: a router journal line "NAME hit its usage limit, paused" newer than the watch.
- `run-ok RUN_ID`: GitHub Actions run RUN_ID (for example a deploy) ended with success; if it ends any other way the comment says "run failed". The only condition that calls gh, at most once per 5 minutes while such a watch is live.

Optional `--check CMD` on `add`: a tool under `tools/` (no shell, other paths refused). It runs once on a match; its output and exit code go into the evidence.

Ready-made check: `tools/check-remote-worker-status` (#833, for #717). It runs `ssh ctl@HOST status` for each remote roster row. Exit 0: every user has a non-null `status`. Exit 1: a user is null or missing (prints the user and the raw reply). Exit 2: ssh failed or the reply was not JSON. At most 20 lines.
- `router-reason TEXT`: a router journal line (claude-work.log) containing TEXT, newer than the watch.

## What happens
The health check `watch-verify` (checks.conf, #1890; it was a user timer) runs `tools/watch-verify check` every minute: only local reads, no gh calls. On the first match it captures once: time (server local, CST), the fact, `free -m`, load, the last router log lines, the worker roster (last row of router-history.jsonl) and a screenshot of the live app (`tools/snap-live-app --force --no-cards`; the comment names the PNG path in its state dir). Then one comment goes to the card with `tools/secretary say`; the manager judges pass or fail. A watch that expires posts one "condition never happened" comment. A failed post is retried with the saved evidence.

## Install
Nothing to install: run-health-checks runs it. An old `watch-verify.timer` is disabled by install-continuous-work.sh (#1890).

## In How-to-test texts
Write "auto-checked by watch" for a step the watch covers, so the user is not asked to catch it. First use: #797, `load>LIMIT`: claude5 still starts, local shows "local busy".

## Tests
`bash tests/test_watch_verify.sh` (fake /proc files, fake router log, fake secretary and snap tools).

## Workers verify, not the user
Since 2026-12-30 (#4347, RCA [0109](../rca/0109-verify-still-targets-user.md)) a worker verifies each card by peer review, not the user:
- The peer is never the worker that built the card.
- A card that changes a screen needs a `tools/run-app-flow` run at 390x844 with one screenshot per step. Grep-only evidence does not count.
- P0 Verify backlog (#4515, #4637, RCA [0150](../rca/0150-p0-verify-backlog.md)): a local worker in `p0-standby` with nothing to start (not even a rebase of its own PR) gets one `route-start W --peer-verify` run while `tools/pick-peer-verify --count` prints `VERIFY-BACKLOG N` with N > 0: one run per worker at a time, `PEER_VERIFY_GAP_MIN` (10) min apart, `ROUTE_PEER_VERIFY=off` stops it. The run picks the oldest open `p0-of-N` Verify card whose PR it did not build, runs the card's test steps, and ends with `--pass CARD` (card to Done) or `--fail CARD --run DIR` (a Queued `p0-of-N` problem card naming the kept run). `--pass` and `--fail` refuse the card's builder (exit 3). It never edits code, pushes or merges. The P0-STANDBY alarm line ends with "; Verify backlog N".
- No new code may ask the user for How to test steps: `tools/check-no-user-test-path` fails on a path not in `tools/no-user-test-path.allow` (each line names the card that removes it).
