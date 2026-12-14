# health-checks

One manifest, one timer (#224, plan: [wiki/plans/health-checks.md](../../../wiki/plans/health-checks.md)). `checks.conf` lists each check, how often it runs and what a failure does. `run-health-checks.timer` fires every minute and runs only the checks that are due. A check that starts failing opens one P1 card on the board (`tools/board add Queued ... --label P1`); it opens no more cards until it has passed once.

## Files
- `checks.conf`: the manifest (format in its header).
- `checks/`: the check scripts. Exit 0 = ok; the first output line is the reason shown in the card.
- `run-health-checks.py`: the runner (stagger, timeout, lock, state).
- `run-health-checks.{service,timer}`: the user timer.
- `tests/test_run_health_checks.sh`: fake clock, checks and card.

## First checks
- `disk-memory`, every 15m: / and home at most 90% full, RAM at most 90% used.
- `cpu-load`, every 15m: 15-minute load at most 2 per CPU.
- `vpn-snapshot`, every 1h: the WireGuard handshake snapshot (read by the VPN login alert) is under 10 min old.

Later PRs (see the plan): status line vs Now (3h), app pages via Haiku (6h), auto-fix.

## Install (user timer, no root)
```
cd ~/claude-setup
M=modules/monitoring/health-checks
U=~/.config/systemd/user
cp $M/run-health-checks.* $U/
systemctl --user daemon-reload
T=run-health-checks.timer
systemctl --user enable --now $T
```
Check: `python3 $M/run-health-checks.py --list` shows each check and its minute; `journalctl --user -u run-health-checks` shows results.

The P1 label must exist in the board repo (`gh label list`).

## Undo
```
T=run-health-checks.timer
systemctl --user disable --now $T
U=~/.config/systemd/user
rm $U/run-health-checks.*
```
