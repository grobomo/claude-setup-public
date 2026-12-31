# security-guard (#258), phases 1, 1b, 2, 3 and 4

Flags drift of security boundaries (receptionist tool limits, Claude settings and hooks, listening ports, timers, token file modes) against a baseline the user approved. Flag only: it never reverts anything. Plan: [wiki/plans/security-guard.md](../../../wiki/plans/security-guard.md).

## Parts
- `check-security-drift.py`: the guard itself: `snapshot`, `baseline`, `check`, `intent`, `activity`, `verify-log`.
- `manifest.json`: the list of boundaries to hash (see Manifest below).
- `read-repo-visibility.py`: feeds the `repo-visibility` entry (listed vs actual repo visibility).
- `activity_scan.py`: pure matcher that turns agent transcripts and log files into actions and checks them against the rules; the state and log are kept by `check-security-drift.py activity`.
- `activity-rules/`: the JSON rule files `activity_scan.py` reads (its own README lists them).
- `claude-guard-root-scan.py`: the root scan (phase 3), run as root from a system timer.
- `claude-guard-root-scan.service`, `claude-guard-root-scan.timer`: the system units that run the root scan every 15 min.
- `claude-guard.rules`: auditd rules that watch sudoers, `/usr/local/sbin` and sshd config for the root scan.
- `install-root-scan.sh`: root installer (and `--undo`) for the root scan.
- `claude-guard-approve-anchor.py`: root tool that records a TOTP-approved baseline anchor (phase 4).
- `check-agent-processes`: read-only; lists agent processes (`agent_programs`, default `claude`) on this host and every roster host (`--local`: this host only) and logs one finding for each one whose account is not on the allow-list, or is a worker account the roster places on another host (#4413, #4421).
- `agent-process-rules.json`: manager accounts and recorded operator rules (user, host, reason, ref) for that check; worker accounts come from the org chart.
- `install-security-guard.sh`: user installer: env file, units and timer.
- `tests/`: offline tests (see Tests below) and the helper `run-guard-with-anchor.py`.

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
`manifest.json`: entries with `name`, `path` or `cmd`, a `filter` (raw, sorted, grep:REGEX, block:REGEX, settings, ports, scopes), `show`, `ok_rc`, `needs_root` (skipped until phase 3), `if_readable` (see above).

## Second pass entries (phase 1b, #1030)
- `firewall-zones`: hash of `firewall-cmd --list-all-zones` (runtime rules). `firewall-zone-files`: sha256 of each `/etc/firewalld/zones/*.xml` (saved rules, also the ones not loaded yet).
- `wireguard-config`: sha256 of each `/etc/wireguard/*.conf`. WireGuard peers (`wg show` needs root) come from the root scan (phase 3).
- `repo-visibility`: `read-repo-visibility.py` reads the table in `wiki/inventory/projects.md` and runs `gh repo view OWNER/NAME --json visibility` per repo (OWNER is the logged-in account; the wiki only has the placeholder). One line per repo, `NAME listed=private actual=public`, so a repo made public is drift. A failed gh call is a finding.
- `gh-token-scopes`: the `x-oauth-scopes` header of `gh api -i user`, scope names only, sorted (the body with account details is dropped). Fine-grained tokens send no header; that is recorded as its own value.

`if_readable: true` (manifest): for root-only files this user may not read (`/etc/firewalld` is root 750, `/etc/wireguard` root 700, and polkit may refuse `firewall-cmd`). Unreadable at baseline AND now: no finding (`baseline` prints a warning so you know it is not checked; phase 3 reads it as root). Readable at baseline but not now: `unreadable` finding. Unreadable before, readable now: `drift`.

## Root scan (phase 3, #1035)
Sudoers and other root-only boundaries. `claude-guard-root-scan.py` runs as root from a system timer (`claude-guard-root-scan.{service,timer}`, every 15 min) and writes `/var/lib/claude-guard/root-scan.json` (root:root 644: claude can read it, not write it, so a claude-side tamper cannot hide sudoers drift). It holds hashes, modes, counts and names only, never rule text:
- `/etc/sudoers` and each `/etc/sudoers.d` file: sha256, owner, mode; `bad` when not root-owned or group/other writable (sudo skips such files quietly).
- `visudo -c` ok yes/no.
- `sudo -l -U USER` for root and each login user (uid >= 1000, real shell): sha256 of the output, counts of rules, NOPASSWD rules and ALL rules.
- sha256 of each regular `/usr/local/sbin` file (gsu scripts; read with lstat, a symlink is recorded as `{"link": true}`, never followed, and listed in `sbin_bad`, which the guard reports every run), of `sshd -T`, WireGuard peer public keys, members of wheel (from /etc/group).
- `audit`: hits of the auditd key `claude-sudoers` since the last run (`ausearch --checkpoint`): count and (auid, exe) pairs, never file names. Rules: `claude-guard.rules` (watches sudoers, sudoers.d, /usr/local/sbin, sshd_config and sshd_config.d).

The guard entry `root-scan` (filter `rootscan`) hashes the stable part (all but time, audit, errors), so a sudoers change is `drift`; the detail starts with the NOPASSWD counts. Every run it also reports, even if the baseline has them: `root-scan-stale` (file older than 1 h), `root-scan` (visudo fail, bad file mode, scan errors) and `root-change` (audited changes, with auid and exe).

Install (root, via the approval queue, after the user's yes): card #1043, steps in `wiki/queue/1043.steps` (#1052). Pinned gsu-file steps copy the 4 files to `/usr/local/share/claude-guard/` (0644) and this installer to `/usr/local/sbin/claude-install-root-scan`, then run it. Run from `/usr/local/sbin` it reads its files only from that fixed folder (no env var or flag changes it), and refuses a source that is a symlink, a symlinked folder or not a regular file. Run from the repo it reads the files next to itself. A change to any of the 5 files needs new hashes in the steps file. It copies the script to `/usr/local/sbin/claude-guard-root-scan` (755), the units, and the rules (640), loads the rules (`augenrules --load`) and starts the timer. The test hooks `--test-root` (scan) and `--dest` (installer) are refused when run as root: as root they would run fake tools or delete through a planted symlink. Undo: `install-root-scan.sh --undo` (stops the timer, removes the files and `/var/lib/claude-guard`, reloads the rules). Live test after install: touch a harmless file in `/etc/sudoers.d` via gsu, wait for the next run, see `drift root-scan` and `root-change root-scan: ... AUID via /usr/bin/touch`, then remove it.

## 2FA anchor (phase 4, #1053)
A baseline anchor counts only after a TOTP approval ([totp module](../../security/totp/README.md)). `claude-guard-approve-anchor.py` (root) writes `/var/lib/claude-guard-anchor/anchor.json` (root 644) only if `approve.py check --consume` passes for the exact text `security-guard baseline anchor SHA`. Flow, all as root via gsu:
```
X=claude-guard-approve-anchor.py
B=BASELINE_FILE
T=$($X text --baseline $B)
approve.py request --id ID --text "$T"
approve.py confirm --id ID
$X accept --baseline $B --id ID
```
The guard uses that file when it exists: a different `--anchor` or `GUARD_ANCHOR` is `anchor-unapproved`; an unsafe file (not root-owned, group/other-writable, bad JSON) is `anchor-2fa`. `GUARD_REQUIRE_2FA=1` makes a missing file a finding too. `install-security-guard.sh` refuses any anchor but the approved one. The file is outside `/var/lib/claude-guard`, so the root scan `--undo` keeps it. The guard reads the anchor file path and owner only from constants in the code, never from env (a user unit's env can be set with `systemctl --user set-environment`); tests use `tests/run-guard-with-anchor.py`. Test hooks `--approve-tool`, `--anchor-dir` are for tests; the tool refuses the first two as root. Revert is still not built.

## Run it every 15 minutes
The `run-security-guard` job of `login-alerts.timer` (`../ssh-login-alert/login-alerts.service`, #1948, #2621) runs `check --chats ...` every 15 min. `install-security-guard.sh ANCHOR OWNER/REPO#N` writes `~/.config/claude-setup/security-guard.env` (mode 600: the anchor and the report target), copies the login-alerts units and enables that timer. It refuses unless the saved baseline hashes to ANCHOR, so a baseline nobody approved cannot be installed by mistake. Run it only after the user approved the baseline (2FA, #249). Findings make the unit fail on purpose (exit 1): `systemctl --user --failed` shows it.
```
cd modules/monitoring/security-guard
sh install-security-guard.sh \
  ANCHOR OWNER/REPO#N
```
Undo: `systemctl --user disable --now login-alerts.timer`, then delete the env file.

## Heartbeat
Every run writes `last-run` (time and finding count). The health check `security-guard` (`health-checks/checks/check-security-guard-heartbeat.sh`, every 15 min, P1 card on failure) fails when it is older than 1 h or missing, so a stopped guard is not silent. Before install (no env file) it passes.

## Tests
`bash tests/test_check_security_drift.sh` (44 checks; 32-44 are phase 1b with a fake `gh` and `firewall-cmd` on PATH) and `bash tests/test_approve_anchor.sh` (22 checks: phase 4, fake approve tool) and `bash tests/test_install_and_heartbeat.sh` (20 checks: installer, units, heartbeat) and `bash tests/test_root_scan.sh` (39 checks: root scan on a fake root with fake visudo/sudo/sshd/wg/ausearch, guard findings, installer `--dest`, sbin symlinks, test hooks refused as root, fixed source folder and symlinked sources, #1052). No network, no root.

Status: scripts, tests, timer units and heartbeat. Not installed yet: needs the user's baseline approval. Root scan built (#1035), not installed: queued as #1043 (#1052), waits for the user's yes on the gsu run. Open: comment feeds (GitHub issue comments) are not scanned.
