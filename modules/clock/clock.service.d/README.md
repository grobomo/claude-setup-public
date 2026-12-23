<!-- Index: clock/clock.service.d README || the clock.service drop-in and how to change it (#2456) -->
# clock.service drop-in

A systemd drop-in for `clock.service` (#2094). It is a drop-in so the unit pinned by wiki/queue/2073.steps stays byte-equal. A draft: not installed. Install target: `/etc/systemd/system/clock.service.d/`.

- `jobs.conf`: sets `CLOCK_JOBS_DIR` (the repo's [../jobs.d/](../jobs.d/README.md)), `CLOCK_STATE_DIR`, `SHIP_DIR` and `SHIP_TIMEOUT`; reads host values (HUB_DB, VPS_HOST, SHIP_SSH_KEY, THIRD_WATCHER_URL_FILE, PUSH_SUBS_FILE, DEADMAN_SUBS_SEND_CMD) from the optional root-owned `/etc/clock/jobs.env`, never from the repo; raises `TimeoutStartSec` to 240.

## Change it

1. Edit `jobs.conf`. Host values go in `jobs.env`, not here.
2. If you add a job, raise `TimeoutStartSec` above the sum of all job timeouts plus the tick work.
3. Check it:

```
grep -c '^Environment' jobs.conf
bash tests/test_clock_hub_readme.sh
```

The second line is run from the repo root. It works if it prints no failure.
