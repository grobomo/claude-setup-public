# Plan: token inventory and expiry alerts (#99)
<!-- Index: Token inventory and expiry alerts (#99) -->

Status: done 2026-12-09. Inventory, 6 h checker and alerts built; the auditd watch from "Next" is built in token-read-audit.md.

Problem: the Claude login expired and nobody noticed.
Research: [token management](../research/2026-12-09-token-management.md).

## Built (2026-12-09)
Module: `modules/monitoring/token-inventory/`.
1. Private inventory table (names, paths, dates; never
   values) in the private wiki: `token-inventory.md`.
2. `check-token-inventory.py`, every 6 h (user timer):
   - listed files exist, owned by you, mode 600/400
   - expiry dates; warns 10 days ahead
   - live checks: `claude auth status`, `gh auth status`
   - unlisted credential-like files under ~/.config,
     ~/.claude, ~/.ssh, ~/.local/state
3. Problems -> comment on a private "Token alerts" issue.
   Posts only when the problem list changes.
4. Tests: 15 (fake HOME, fake claude/gh), shellcheck, CI.

## Why this shape
- No existing tool fits one server without a vendor
  service (research page lists what was checked).
- Fixed check list: the inventory file cannot run commands.
- Same pattern as ssh-login-alert (issue + label + timer).

## Next (needs the user)
- auditd watch on token files (who read them): a root
  step, so a sudo plan first. Asked on #99.

## Check it worked
    systemctl --user list-timers check-token-inventory.timer
    python3 modules/monitoring/token-inventory/check-token-inventory.py --all
