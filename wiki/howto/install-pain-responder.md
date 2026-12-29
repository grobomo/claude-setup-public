# Install the pain responder (Phase 5)
<!-- Index: Install the pain responder || sudo plan with a check per step, rollback, spool and socket check (#2003, part of #1728) -->
Topics: deploy-and-services

Source: modules/pain/pain-responder.service.draft, modules/pain/responder.py, modules/pain/README.md, modules/hub/claude-hub.service, model: wiki/howto/install-clock-and-repair-run.md. Nothing here is installed yet: every step is a gsu (sudo) step for the manager. A worker only wrote the page, the test and one draft fix (below).

Placeholders: `R` is the root-owned clone (`/opt/claude-setup`, the path in `ExecStart=`). Needs first: the hub is installed and running (`claude-hub.service`, install-hub.sh, #1983), so group `claude-hub` and `/run/claude-hub/hub.sock` exist.

## What the unit does

A system unit, `pain-responder.service`. It runs `responder.py --name r1` as a dynamic user (`DynamicUser=yes`) in group `claude-hub`, so it can open the hub socket (mode 0660, folder 0750). It writes only its StateDirectory, `/var/lib/pain-responder`: the self-pain spool (`spool/self-pain.jsonl`, `PAIN_SPOOL_DIR`) and runbook flags (`ctl/`, `PAIN_CTL_DIR`). The token comes from `/etc/pain-responder/env` (`HUB_AGENT_TOKEN=`, mode 0600, optional: `EnvironmentFile=-`).

Draft fix (#2003): the draft had no `User=`, so it ran as root, and the spool path fell back to `/root/.local/state/pain`, which `ProtectSystem=strict` makes read-only: the first self-pain write would fail. Added `DynamicUser=yes`, `SupplementaryGroups=claude-hub`, `PAIN_SPOOL_DIR` and `PAIN_CTL_DIR`.

## Sudo plan (gsu)

The gsu batch is the steps file wiki/queue/2145.steps (#2145): it pins the responder files and modules/pain/install-pain-responder.sh into `/opt/claude-setup/modules/pain`, then runs the installer, which does the three commands below (safe to re-run). Undo is `install-pain-responder.sh --undo`. The commands, for reference:

Write it as a sudo plan before the grant. Each line is one command:

```
SUDO PLAN #NNNN (exact commands):
P=/opt/claude-setup/modules/pain
U=pain-responder.service
D=/etc/systemd/system
install -m 0644 $P/$U.draft $D/$U
systemctl daemon-reload
systemctl enable --now $U
```

Why each:

1. `install -m 0644`: systemd loads units only from its search path; root-owned and not writable by others, so the responder cannot edit its own unit. The copy drops `.draft` from the name.
2. `systemctl daemon-reload`: systemd reads unit files only on a reload (systemctl(1)); without it the new unit is "not found".
3. `systemctl enable --now`: `enable` links it into `multi-user.target` (starts at boot), `--now` also starts it now.

Check 1 (file is there, root, 644, valid):

```
D=/etc/systemd/system
U=pain-responder.service
stat -c '%U %a' $D/$U
systemd-analyze verify $D/$U
```

Expect `root 644` and no output from verify.

Check 2 (systemd knows it):

```
U=pain-responder.service
systemctl cat $U
```

Check 3 (running and enabled):

```
U=pain-responder.service
systemctl is-enabled $U
systemctl is-active $U
journalctl -u $U -n 20
```

Expect `enabled`, `active` and no traceback.

## Check: spool and hub socket

The socket: the unit has it in `HUB_SOCKET`, and the hub shows the heartbeat task of `r1` (a leased `pain.responder.heartbeat`, README "Responder core"):

```
U=pain-responder.service
systemctl show -p Environment $U
S=/run/claude-hub/hub.sock
ls -l $S
```

Expect `HUB_SOCKET=/run/claude-hub/hub.sock` and the socket `srw-rw----` group `claude-hub`. Then in the hub tasks (wiki/howto/use-the-hub-api.md, `GET /tasks`) a task `pain.responder.heartbeat` for `r1` is leased; a socket error shows in the journal as a traceback.

The spool: the state dir exists and is the responder's; after a denied runbook (a test case with a runbook not in allowlist.txt) `self-pain.jsonl` appears there:

```
V=/var/lib/private/pain-responder
ls -la $V
ls -la $V/spool
```

(With `DynamicUser=yes` systemd keeps the real dir under `/var/lib/private/` and links `/var/lib/pain-responder` to it, systemd.exec(5).)

## Rollback (gsu)

```
U=pain-responder.service
D=/etc/systemd/system
systemctl disable --now $U
rm $D/$U
systemctl daemon-reload
```

Check: `systemctl status pain-responder.service` says "could not be found". The state dir stays; remove `/var/lib/private/pain-responder` only on purpose (it holds the self-pain spool the clock reads).

## Gaps

- The runbook `restart-unit` (#2156) only writes request files to `/run/pain-responder/restart` (the draft's `RuntimeDirectory`, mode 0755). Since #3089 the fast-lane clock job `pain-restarts` (modules/clock/user-jobs-fast.d/pain-restarts, every minute, decision 0225) applies them from the repo tree as the main user: nothing to install, no user timer. Test: tests/test_clock_job_pain_restarts.sh. Check: `systemctl --user status pain-restarts-pass.service` after a tick. The live end-to-end check (request file readable by the main user in the 0755 runtime dir) is a manager step after the gsu install.
- The runbook `route-now` (#3833) writes `route-now.req` to `/run/pain-responder/route` (`PAIN_ROUTE_DIR` in the draft; the same 0755 runtime dir, since `ctl/` is private to the dynamic user). The fast-lane clock job `claude-route-now` (`tools/route-if-run-ended`, every minute) reads it as the main user and runs one router pass when the request is newer than its done stamp `~/.local/state/pain/route-now.done`. Nothing extra to install.
- The token file `/etc/pain-responder/env` is a secret step (Phase 5 writes it); without it `client_env.token()` raises and the responder exits 1 every 5 s (a restart loop; no request reaches the hub, so no 401). Since #2212 install-hub.sh writes the token to `/etc/claude-hub/service-env/pain-responder.env` (root, 0600, outside the ConfigurationDirectory that systemd may chown to the dynamic user) and a drop-in `pain-responder.service.d/10-hub-token.conf` points the unit at it.
