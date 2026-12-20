# Evidence watch: verify a card when its condition happens (#825)
<!-- Index: Evidence watch: verify a card when its condition happens (#825) -->

For a Verify test that needs a rare condition (server busy, RAM high, a worker paused). Decision: [decisions/0086-evidence-watch.md](../decisions/0086-evidence-watch.md).

## Register
```
tools/watch-verify add 797 --when 'load>4' --for 24h
tools/watch-verify add 800 --when 'ram>90%'
tools/watch-verify add 801 --when 'worker-paused claude3'
tools/watch-verify add 802 --when 'router-reason local busy'
tools/watch-verify list
tools/watch-verify cancel 797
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
A user timer runs `tools/watch-verify check` every minute: only local reads, no gh calls. On the first match it captures once: time (server local, CST), the fact, `free -m`, load, the last router log lines, the worker roster (last row of router-history.jsonl) and a screenshot of the live app (`tools/snap-live-app --force --no-cards`; the comment names the PNG path in its state dir). Then one comment goes to the card with `tools/secretary say`; the manager judges pass or fail. A watch that expires posts one "condition never happened" comment. A failed post is retried with the saved evidence.

## Install (once, as the user)
```
cp modules/comms-app/watch-verify.service modules/comms-app/watch-verify.timer ~/.config/systemd/user/
systemctl --user daemon-reload && systemctl --user enable --now watch-verify.timer
```
Log the change in the private server changelog.

## In How-to-test texts
Write "auto-checked by watch" for a step the watch covers, so the user is not asked to catch it. First use: #797, `load>LIMIT`: claude5 still starts, local shows "local busy".

## Tests
`bash tests/test_watch_verify.sh` (fake /proc files, fake router log, fake secretary and snap tools).
