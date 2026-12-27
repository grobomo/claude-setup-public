# monitoring/token-inventory

Keeps a list of every credential on the server (never the value)
and checks it every 6 hours:
- each listed file exists, is yours, mode 600 (or 400)
- expiry dates warn 10 days ahead (WARN_DAYS)
- live login checks: `claude auth status` (logged in, and
  `loginExpiresAt`), `gh auth status`
- each worker user's own Claude login (#3380; #3503: a setup-token
  login is checked with the token loaded, expiry = token file mtime +
  365 days; `--all` prints renewal batches from RENEW_GROUPS, due 5 days
  before the first expiry in each group): `claude auth status`
  run through `tools/as-worker` (no new sudo rule); 10 days or less
  to `loginExpiresAt`, or logged out, is a problem. A worker it
  cannot read is one `skipped (WHY)` line in `--all`, never a
  problem. Workers: claude2..claude9 that exist (not you), or
  WORKER_USERS (space list).
- no unlisted credential-like files under ~/.config, ~/.claude,
  ~/.ssh, ~/.local/state

When the problem list changes it posts one comment to a PRIVATE
GitHub issue (one problem = one post, then "all clear again").
It runs from a systemd user timer, not from Claude, so it still
reports when Claude's own login has expired.
Why: research wiki/research/2026-12-09-token-management.md,
plan wiki/plans/token-inventory.md.

## Files
- `check-token-inventory.py`: the checker (files, expiry, live logins, unlisted files); posts when the problem list changes.
- `install-token-inventory.sh`: installs the systemd user timer and env file.
- `make-token-audit-rules.py`: makes the audit rules that log reads of the listed token files.
- `tests/`: `test_check_token_inventory.sh` tests `check-token-inventory.py` (fake HOME, claude and gh); `test_make_token_audit_rules.sh` tests `make-token-audit-rules.py` (fake HOME and inventory).

## First time
1. Write the inventory (private, mode 600), default path
   ~/claude-setup-private/wiki/token-inventory.md
   (or set TOKEN_INVENTORY):

   | name | kind | path | check | expires | can do | used by | rotate |
   |---|---|---|---|---|---|---|---|
   | Claude login | cred | ~/.claude/.credentials.json | claude-auth | auto | ... | ... | claude auth login |
   | GitHub CLI | cred | ~/.config/gh/hosts.yml | gh-auth | unknown | ... | ... | gh auth refresh |
   | tool config | ignore | ~/.config/myapp/*.env | none | - |

   kind: `cred` or `ignore` (a glob the scan skips).
   check: `none`, `claude-auth`, `gh-auth` (a fixed list; the
   file never supplies commands). expires: YYYY-MM-DD, never,
   unknown, or auto (from the check).
2. Try it:

       P="python3 -I"
       $P check-token-*.py --all

3. Install the timer:

       R=OWNER/PRIVATE-REPO
       sh install-token-*.sh $R

## Master log (#2922)
Each run also writes one line per finding class to the master log
(part `tokens`): `token.expiring` at level 2 (expired or inside
WARN_DAYS) and `token.unknown` at level 1 (all other problems). The
message has a count and row names, never a value. A failing master-log
never changes the exit code. Test: `tests/test_token_inventory_master_log.sh`.

## Check it worked
    S="systemctl --user"
    J="journalctl --user --no-pager"
    T=security-checks.timer
    $S list-timers $T
    $J -u check-token-inventory -n 5
and the "Token alerts" issue has a "Token check" comment.

## Tests
    bash tests/test_check_token_*.sh

## Undo
    S="systemctl --user"
    T=security-checks.timer
    $S disable --now $T
    cd ~/.config/systemd/user
    rm check-token-inventory.*
    cd ~/.config/claude-setup
    rm token-inventory.env
