# Plan: re-scope the VPS restore drill card (#1950)
<!-- Index: Restore drill re-scope (#1950) || step status of install-vps-restore, 3 options for the left steps, one recommended -->
Topics: deploy-and-services security

Status: proposed 2026-12-31 (card #4884, part of #1950 and #1728). The manager answered that the old premise is stale: the hosted third watcher was removed in #2790 (wiki/howto/install-vps-restore.md:169), so no third watcher account or secret is needed. This page builds nothing: no script, no steps file, no secret. The manager picks an option in a decision record and files the build cards. Step 7 (the live drill) stays after the build.

## Phases

Doc-only plan, no buildable step on this card. After the manager picks an option in a decision record, the build cards are: 1. keys and authorized_keys lines (steps 1, 3); 2. clone and user units (steps 2, 4c); 3. daily preflight (step 6); 4. the live drill (step 7, quiet hour).

## 1. Every step of the how-to today

Evidence for "done": a steps file retired after its run (git log, "Retire applied gsu steps"). A steps file still in wiki/queue/ is not counted as run. The server changelog is private and not readable by a worker, so no step is marked done on its word.

- Step 1: Three ed25519 keys (ship-backup, deadman-ping, takeback)
  - State: left
  - Evidence: No steps file creates them. `install-deadman-ping-key` needs `~/.ssh/deadman-ping.pub` to exist (wiki/queue/1970.steps:1).
- Step 2: VPS clone, state dirs, tokens file
  - State: left
  - Evidence: No applied steps file. The tokens file is a secret by hand.
- Step 3: Forced-command lines, 3 keys
  - State: partly queued
  - Evidence: deadman-ping line: in wiki/queue/1970.steps (step 1 there), file still queued, so not confirmed run. ship-backup and takeback lines: left.
- Step 4a: Main-host system units: clock drop-in, jobs dirs, clock.timer
  - State: done
  - Evidence: wiki/queue/2146.steps, retired 2026-12-22 (commit 75183ad21).
- Step 4b: `/etc/clock/jobs.env` from the private values file
  - State: done
  - Evidence: wiki/queue/2842.steps, retired 2026-12-25 (commit a43b4e3e1). The private values file itself is the manager's.
- Step 4c: VPS user units (`install-vps-user-units.sh`) and `enable-linger`
  - State: left
  - Evidence: Runs as the VPS user, no sudo; linger needs root on the VPS.
- Step 5: Hosted third watcher
  - State: obsolete
  - Evidence: Removed in #2790 (wiki/howto/install-vps-restore.md:169).
- Step 6: Daily preflight
  - State: left
  - Evidence: Needs 2 first; the daily timer comes with 4c.
- Step 7: Real drill
  - State: after the build
  - Evidence: tests/live/restore-drill.sh; a quiet hour; post alert delay, restore minutes, event ids on #1728.
- Step -: Deadman VPS secrets (GitHub token, push signing key)
  - State: queued
  - Evidence: wiki/queue/1970.steps; not part of the restore.

Left, in short: the non-root ssh and user work on the VPS and the main-host user (keys, clone, authorized_keys lines, user units, preflight), plus the one VPS-target secret. The how-to's own text ("Nothing here is installed yet", its Gaps section) is partly stale and should be refreshed by the chosen build.

## 2. Options for the left steps

Common facts: one key per job (decision 0161: `receive-backup`, `deadman-record`, `takeback`), `restrict` in every line, a forced command reads no client command. The VPS user has no sudo. Secrets never enter the repo.

### (a) Fixed, checksummed ssh scripts run by the worker user

A few scripts in modules/restore/ (like `install-deadman-ping-key`, modules/deadman/README.md) that the worker user runs: make the three keys, append the forced-command lines over ssh (once, idempotent), clone the repo on the VPS, run `install-vps-user-units.sh`, then `restore-hub --preflight`. Each script is pinned by SHA-256 in a reviewed list and refuses bad input before any ssh call.
- Needs: a worker-run ssh key with access to the VPS user (to write authorized_keys once); the VPS target USER@HOST (a secret by the rules: never in wiki or PR), held in a private 0600 file under the worker user's config; one `enable-linger` line run as root on the VPS, once, by the manager.
- Risk: the bootstrap key can log in to the VPS user, which is stronger than any forced-command key. Mitigation: use it only for the bootstrap and remove its authorized_keys line afterwards (the script has a `--revoke`). A bug in a script acts on the VPS as that user, but that user owns nothing else.
- Undo: each script has `--undo` (remove the lines, keys, clone, units); revoke the bootstrap key line.

### (b) Reuse the cross-host peer restore (#3882, wiki/plans/cross-host-recovery.md)

Let phases 2, 3 and 7 of that plan (health status file, repair key with an allowlist, one key per job) carry the same keys and forced commands, and phase 9 (one gsu steps file) install them.
- Needs: those phases built first (none is built: wiki/plans/cross-host-recovery.md "As-is"), plus the VPS-target secret and sudo in phase 9.
- Risk: blocks the restore drill behind 9 phases; the repair key widens what a peer may run (an allowlist, more surface than a backup-only key). Phase 4 would drop the human `--go` of takeback, a separate decision.
- Undo: per phase, revert the PR; keys are removed by deleting their authorized_keys lines.

### (c) One manager-run bootstrap script, then worker-only

The manager runs one fixed script once on each host (key creation and the authorized_keys lines, read from `.pub` files), and workers do everything after that with the three forced-command keys only (no login key exists).
- Needs: one manager session on both hosts (about 15 min); the VPS-target secret stays in the manager's private file.
- Risk: lowest credential exposure (no login key held by a worker); but it needs the manager's time and the VPS clone and user-unit steps still need a login. They could use the manager's run too, which leaves workers with only step 6 and 7.
- Undo: same `--undo`; delete the lines.

## 3. Research (rule 7)

- Reddit: two queries, tally 0 for, 0 against. The ssh forced-command query (r/sysadmin) and the restore-drill query (r/selfhosted) both came back with threads on other topics and no comments about forced-command keys, restore drills or dead man's switches. The only near hit was a listing title, "My n8n backup ran green for 9 months and saved nothing" (a backup cron copied the wrong folder, found by accident): no comments were read, so it is a title, not evidence. It fits the premise of step 7 (a backup is proven only by a restore), but it changes no option.
- Stack Exchange: one search for serverfault and unix.stackexchange pages on forced-command backup keys returned no Stack Exchange hits (tally 0 for, 0 against). Non-SE sources, used as documentation, not as votes:
  - the sshd man page on `restrict` and `command=` (https://man.openbsd.org/sshd.8), already cited in the how-to;
  - borg serve docs: `command="borg serve --restrict-to-path ...",restrict` for an automated backup key (https://sources.debian.org/src/borgbackup2/2.0.0b20-4/docs/usage/serve.rst);
  - tutorial pages on forced commands (https://www.thomas-krenn.com/en/wiki/Restrict_executable_SSH-commands_via_authorized_keys, https://www.simplified.guide/ssh/restrict-authorized-keys-command): full paths, no world-writable target script, and the script must exist and be executable.
  Tally: all three sources back one forced-command key per job with `restrict`; none describes a bootstrap login key pattern, so that risk in (a) is my reading.

Rule 6 fields: nothing new is installed or downloaded by this page. The options add no third-party part; if (a) or (c) is built they use only ssh, ssh-keygen, git and systemd user units already on both hosts (inventory unchanged).

## 4. Recommendation

Option (a), with the bootstrap login key short-lived. It is smaller than (b) (no dependency on 9 unbuilt phases), needs less manager time than (c) on every re-run, and follows decision 0161. If the manager does not want any worker-held login key, (c) is the fallback; the scripts are the same, only who runs them differs.

## 5. Approval items (listed, not built)

One approval item for the build cards, not for this card:
1. A short-lived ssh login key for the worker user on the VPS user (new secret), and the VPS target in a private 0600 file; plus one root command on the VPS, `loginctl enable-linger USER`, with its own sudo plan (command, why, check: `loginctl show-user USER` shows Linger=yes).
   Undo: remove the key line; `loginctl disable-linger USER`.

## 6. After the build

Build cards, in order: keys and lines (step 1, 3), clone and units (2, 4c), preflight (6). Then step 7 by a later worker in a quiet hour: post alert delay, restore minutes and event ids on #1728.
