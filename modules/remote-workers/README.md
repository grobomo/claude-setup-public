# remote-workers: drive workers on a second server (#319)

Step 1 of [the VPS2 plan](../../wiki/plans/vps2-workers.md): the control scripts and their tests. Nothing here is installed yet; step 3 (a sudo plan the user approves) installs them.

## What runs where

```
router here --ssh--> ctl@SERVER
  forced command: worker-ctl
    sudo -u WORKER worker-launch
      claude -p (one run per worker)
```

- `worker-ctl`: the only program the control key can run. It reads `SSH_ORIGINAL_COMMAND` (sshd puts the client's command there when the key line has `command=`; see `man sshd`, AUTHORIZED_KEYS FILE FORMAT), checks it strictly and refuses anything else. Verbs: `start USER CARD [EFFORT]` (prompt on stdin, max 64 KB), `status [USER]`, `result USER CARD`, `stop USER [CARD]`, `sweep`, `caps` (one line per start form this copy takes; the router sends EFFORT only to a host whose `caps` lists it, so an older copy that refuses a third start token still gets runs, #4036). Usage and exit codes: the docstring at the top of the file.
- Verb `runs [USER]`: last 24 h
  (#1399) of start/end events.
  `measure-worker-busy` reads it. It counts run steps only (not du or rules-sync), ends a crash-open run at the next start, and `--causes` prints idle minutes per router state from `router-worker-ticks.jsonl` (one row per worker per tick, bounded to 1 MB).
- `worker-launch`: runs as the worker (through one sudo rule). It owns all of the worker's route files, so the control account never reads a worker's home. One run per worker at a time (a lock held for the whole run). It starts claude through `choom -n 600 --` (#814, util-linux) so a remote OOM kill hits a worker, not the manager; `ROUTE_OOM_ADJ` 0 or empty turns it off, no choom means a plain start plus a line in CARD.err. Check: `cat /proc/PID/oom_score_adj` for the claude PID. Since #4125 it sets `CLAUDE_WORKER_RUN=1` before claude starts: the repo's SessionStart hook then runs `tools/run-worker-start-prep --hook` (detached, best effort), the same run-start housekeeping a local run gets from `tools/route-start`; a person's session and the manager's `claude -p` helpers lack the marker, so the hook does nothing there. Test: `tests/test_run_worker_start_prep_parity.sh` (repo root). Changes reach the host by a deploy-fleet request in `wiki/queue/deploy-requests.json` (tag `remote_workers`).

## First steps

Read the script header, then run the safe tests (no root needed):

```
cd modules/remote-workers
sed -n 1,40p worker-ctl
T=tests
bash $T/test_worker_launch_status.sh
bash $T/test_worker_launch_oom_adj.sh
```

## First-time install (step 3, as root)

Preferred: the vps-builder role `vps_remote_workers` (tag `remote_workers`, run by the deploy-fleet workflow; decision 0062) does all of this. Manual steps, for reference:

```
LX=/usr/local/libexec/claude-setup
install -d -m 755 $LX
install -d -m 755 /etc/claude-setup
install -m 755 worker-ctl $LX/
install -m 755 worker-launch $LX/
```

Then, for control account CTL and workers W1, W2:
- File `/etc/claude-setup/workers.allow`: one worker name per line, root-owned, mode 644 (worker-ctl refuses a file others can write).
- File `/etc/sudoers.d/worker-ctl` (mode 440, check with `visudo -c`): `CTL ALL=(W1,W2) NOPASSWD: /usr/local/libexec/claude-setup/worker-launch`
- CTL's `~/.ssh/authorized_keys`, one line: `restrict,no-pty,from="HOME_IP",command="/usr/local/libexec/claude-setup/worker-ctl" KEY`. CTL needs a normal login shell: sshd runs the forced command through it.
- Each worker needs `~/claude-setup-public` and a `claude` on PATH (steps 4-5).

## Test

- `tests/`: five tests: `test_remote_workers_master_log.sh` (the master-log lines, #2969), `test_worker_launch_oom_adj.sh` (the choom OOM setting) and `test_worker_launch_status.sh` (status lines of `worker-launch`) and `test_host_stats_inodes.sh` (the inodes %) run anywhere; `test_worker_ctl.sh`, as root in a throwaway container only (it adds users, a sudoers file and an sshd). CI runs it in `almalinux:10`, plus a mutant (`MUT=recycle`) that must fail check 5a.

## Not yet (later steps)

- WIP push before stop (#326): needs git on the server (step 3/5).
- Memory limits per worker (systemd slices, plan item 7): step 3.
- Router side (ssh calls, roster, `ROUTE_REMOTE`): step 2.
