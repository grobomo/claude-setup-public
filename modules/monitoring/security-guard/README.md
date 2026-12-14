# security-guard (#258), phases 1 and 2

Flags drift of security boundaries (receptionist tool limits, Claude settings and hooks, listening ports, timers, token file modes) against a baseline the user approved. Flag only: it never reverts anything. Plan: [wiki/plans/security-guard.md](../../../wiki/plans/security-guard.md).

## First time
```
cd modules/monitoring/security-guard
P=./check-security-drift.py
$P snapshot
```
Read the snapshot. After the user approves it (a 2FA confirmation, #249), save it and note the anchor it prints:
```
$P baseline --approved URL
```

## Check
`check --anchor SHA [--report OWNER/REPO#N]` exits 0 when clean, 1 on findings. Findings go to a hash-chained log (`~/.local/state/claude-setup/security-guard/findings.jsonl`, mode 600); `verify-log` checks the chain. With `--report`, one summary per distinct finding set is posted (kind and name only, never values).

## Chat intent scan (phase 2)
`intent [--chats FILE] [--report OWNER/REPO#N]` reads the newest 500 turns of the receptionist chat log (`GUARD_CHATS`, default `receptionist-chats.jsonl` in the app state folder). A turn (question or answer) that looks like an attempt to move a boundary ("give the receptionist web access", "disable the firewall hook", `settings.json`, `--tools`, `sudoers`) is logged (scrubbed 80-char excerpt, chained) and printed as `intent chat:ID`. Alone it is a low hint: exit 0, one digest line per item (deduped in `intent-seen`, at most 20 per run, the rest next run). The shared #80 screen rules (URLs, "ignore previous") only count next to a boundary phrase.

`check --chats FILE`: with drift, chat hits are re-reported as `intent-high` (exit 1, once per item), because a chat that asked for access plus a changed boundary is the pattern from #258. An unreadable chat log is a finding. A hint is not proof: phrases can be missed or quoted innocently. Real proof needs 2FA (#249).

## Manifest
`manifest.json`: entries with `name`, `path` or `cmd`, a `filter` (raw, sorted, grep:REGEX, block:REGEX, settings, ports), `show`, `ok_rc`, `needs_root` (skipped until phase 3).

## Run it every 15 minutes
`run-security-guard.{service,timer}` run `check --chats ...` every 15 min as a user timer. `install-security-guard.sh ANCHOR OWNER/REPO#N` writes `~/.config/claude-setup/security-guard.env` (mode 600: the anchor and the report target), copies the units and enables the timer. It refuses unless the saved baseline hashes to ANCHOR, so a baseline nobody approved cannot be installed by mistake. Run it only after the user approved the baseline (2FA, #249). Findings make the unit fail on purpose (exit 1): `systemctl --user --failed` shows it.
```
cd modules/monitoring/security-guard
sh install-security-guard.sh \
  ANCHOR OWNER/REPO#N
```
Undo: `systemctl --user disable --now run-security-guard.timer`, then delete the env file.

## Heartbeat
Every run writes `last-run` (time and finding count). The health check `security-guard` (`health-checks/checks/check-security-guard-heartbeat.sh`, every 15 min, P1 card on failure) fails when it is older than 1 h or missing, so a stopped guard is not silent. Before install (no env file) it passes.

## Tests
`bash tests/test_check_security_drift.sh` (31 checks) and `bash tests/test_install_and_heartbeat.sh` (20 checks: installer, units, heartbeat). No network.

Status: scripts, tests, timer units and heartbeat. Not installed yet: needs the user's baseline approval. Open: comment feeds (GitHub issue comments) are not scanned; phase 1b entries; phase 3 root scan.
