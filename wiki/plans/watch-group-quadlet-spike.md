# Plan: Watch group Quadlet spike (#2817)
<!-- Index: Watch group Quadlet spike || plan only: which deadman parts fit a Quadlet unit, mounts, secrets, rootless vs root, go/no-go tests (#2817, part of #1728) -->
Topics: deploy-and-services security

Status: proposed, 2026-12-24. Phase 2 of [watch-group](watch-group.md); decision [0207](../decisions/0207-pod-watch-no-hosted-service.md) ("containers later"). This is a spike plan only. Nothing is installed or changed; an install is a later manager step.

## Phases

No buildable steps: this is a spike plan only. The later install card follows the go/no-go list below.

## Goal
Decide, with evidence, whether the deadman parts can run as Podman Quadlet units on AlmaLinux 10, and write the yes/no tests a later install card must pass. Quadlet: a `.container` file that systemd turns into a service at boot or `daemon-reload` (the `podman-system-generator`). Docs: https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html and https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/building_running_and_managing_containers/assembly_porting-containers-to-systemd-using-podman

## Checked on this host (2026-12-24)
- podman 6.1.4 (el10 package) is present, and `/usr/libexec/podman/quadlet` and the `podman-system-generator` exist. Quadlet needs no extra package here.
- All parts are stdlib Python (modules/deadman/README.md), so the image needs only a Python base, no pip.

## The parts
Common: no part needs the network except `group-beat` (ssh out) and the alert channels in `deadman-check`. Each part reads its code from the repo, so mount the repo read-only instead of baking an image per change.

### deadman-record (receiving end)
- It is not a daemon: sshd runs it as the forced command (`command="..."` in authorized_keys). A container cannot be the forced command without `podman run` inside it, and that gives the ssh key a way to run containers.
- Option A (recommended): leave it on the host as a script. It is tiny, has no network and no secrets, and the forced command is the security boundary.
- Option B: forced command is `podman run --rm -i --network=none ...`. Costs about a second per beat and puts podman into the key's blast radius. Needs the tests below to show `restrict` still holds.
- Mounts if B: repo read-only; `DEADMAN_DIR` (read-write; state, `pod/NAME.json`). Secrets: none.
- Verdict: no-go for Quadlet (not a service); keep on host.

### deadman-check (the checker)
- Today a oneshot service plus a 1-min timer (modules/restore/units/deadman-check.*). Quadlet fits: a `.container` with `Type=oneshot` semantics is awkward, so use a `.container` that runs the check and exits, started by the existing timer (`[Service]` section in the `.container` file passes through to the unit).
- Mounts: repo read-only; `DEADMAN_DIR` read-write (ping.json, pod/, alert latches); `POD_PEERS` file read-only; the clock file (`HUB_CLOCK_FILE`) read-only if used.
- Secrets: channel files from `DEADMAN_CHANNELS`: the webpush VAPID key and the push-subs copy, and the GitHub token. channels.py refuses a secret that is a symlink, not owned by the running user, or group/other readable. Mount each file read-only; rootless the container user must own it (`UserNS=keep-id`). Use Podman secrets (`Secret=` in the unit) only if the ownership check is adapted, which is a code change and out of scope here.
- Network: needs outbound https (push service, GitHub API), and ssh for the `group-beat` it runs after the check.
- Verdict: candidate, with the key problem below.

### group-beat (beat sender)
- Runs after the check (plan: "beat after check"), so it shares the checker's container, or is its own oneshot run by the same timer.
- Needs: peers file read-only; its own ssh private key (read-only, mode 0600, owned by the running user), and a `known_hosts` file read-only (`BatchMode=yes` fails on an unknown host). The image needs an `ssh` client (`openssh-clients`).
- Secret: the ssh private key. In a container it is one more place the key lives. Keep it a bind mount of a single file, never in the image.
- Verdict: candidate. It is the part that gains least from a container (the key is its only secret and the container does not reduce it).

## Rootless vs root
- Rootless (the user's own account) is the default to try: no root daemon, files stay owned by the user, and the forced-command ssh key lives in that user's authorized_keys. Quadlet files go in `~/.config/containers/systemd/`, and the units run as user units. Needs lingering (`loginctl enable-linger`) so they run with nobody logged in; that is a sudo step for the manager.
- Root: files in `/etc/containers/systemd/`. Not needed: no part binds a low port or needs a device. Avoid.
- Bind mounts on SELinux (enforcing on el10): add `:Z` or `:z` to a mount, or label the directory; read-only repo mounts need `:ro,z`. Check with `ausearch -m avc` after the first run.
- Time: the container clock is the host clock; `deadman-check` uses it unless a clock file is mounted.

## Risks
1. Secrets ownership: channels.py's owner/mode checks can fail inside a user namespace (files look owned by another uid). Test, do not assume.
2. A container that fails to start silently stops the checker; the watcher of the watcher is the other node (decision 0207), but a Quadlet error shows only in `journalctl --user`, so add a check that the unit exists and ran in the last 2 min.
3. Image source and updates: use the AlmaLinux base image from a registry the manager has vetted (rule 6) pinned by digest; a floating tag changes the checker without a review.
4. A one-minute container start adds about a second and extra load on a host with 2 CPUs; the timer tick is 1 min, so it fits, but measure.
5. `podman auto-update` is off unless asked for; no unattended image changes.
6. Two code paths (container and host) during a trial: run the container beside the host unit for a week with a different alert key, never both alerting on the same key.

## Open questions (for the manager or the user)
1. Is a container worth it for three tiny stdlib scripts? The gain is isolation from the host Python and a pinned runtime; the cost is a second runtime path. A "no" is a valid result of the spike.
2. Which registry and image (digest) are approved under rule 6?
3. Is `enable-linger` for the service user approved (a sudo step)?
4. Should deadman-record stay on the host for good (option A)?

## Go/no-go test list (for the later install card)
Each is a yes/no answer on a scratch user or throwaway node, never on the live watch group first.
1. `/usr/libexec/podman/quadlet -dryrun -user` prints a unit for the `.container` file with no error. Yes = go.
2. After `systemctl --user daemon-reload` the generated unit exists and `systemctl --user start` runs the check once and exits 0.
3. With no ping file the check exits 0 and does not alert (never pinged is not an outage).
4. Fake clock 36 min late: exactly one alert on the `file:` channel, then one recovered (the same test as tests/deadman, run through the container).
5. Secrets: a 0600 token file mounted read-only is accepted; a 0644 one is refused with the secret absent from the error.
6. `group-beat` from the container reaches a second throwaway node and `pod/NAME.json` appears there; a wrong key makes it exit 1 with one stderr line.
7. A forced-command key still cannot run anything but one recorded line (record stays on the host: run the existing test).
8. SELinux: no AVC denial (`ausearch -m avc -ts recent` empty) after steps 2 to 6.
9. Linger: after logging out and back in, the timer still fires.
10. Load: a start-to-exit time under 5 s on this host, 10 runs.
11. Rollback: stop and mask the Quadlet unit, re-enable the host unit; the next tick passes.
Go = all 11 yes. Any no on 1 to 8 = stay on host units.

## Sources
- Decision 0207 and [watch-group](watch-group.md) (Later list).
- Podman Quadlet: https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html
- RHEL 10, Building, running, and managing containers: https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/building_running_and_managing_containers/assembly_porting-containers-to-systemd-using-podman
- modules/deadman/README.md, modules/deadman/deadman-record, deadman-check, group-beat, modules/restore/units/deadman-check.service.
- Reddit: asked via broker (no access here); community opinion not yet checked.
