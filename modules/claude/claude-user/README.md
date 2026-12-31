# claude/claude-user

Makes the Unix account Claude runs as (`claude` by default): not an
admin, no sudo rule, no password, private home. Root work happens
only through gsu runs the admin approves (decision 0030). Plan:
wiki/plans/claude-unix-user.md.

## Parts

- `create-claude-user.sh`: makes the account and checks it stays unprivileged.
- `copy-claude-files-to-user.sh`: copies Claude's files from the admin's home to the account.
- `switch-claude-user.sh`: moves the background units to the account, or back.
- `remove-admin-claude-copies.sh`: removes the admin's old copies (`check`, then `apply`).
- `prepare-claude-first-run.sh`: pre-answers Claude Code's first-run screens.
- `set-transcript-retention.sh`: sets `cleanupPeriodDays` 7 and prunes old `.jsonl.gz` transcripts (#4150).
- `claude-user-items.txt`: the list of what moves, shared by the copy and removal scripts.
- `templates/`: the default dotfiles for a new account.
- `tests/`: one test per script, plus the throwaway-host run (see Tests).

## First-time steps (as the admin)

    S=create-claude-user.sh
    sudo sh $S YOUR_ADMIN_USER

Running it again only checks. It refuses (exit 1) if `claude` is in
wheel/sudo, has a sudo rule, or can write the admin's home; it shows
whether `claude` can READ the admin's home (fix: `chmod 700`).

Needs: useradd (shadow-utils), runuser or su (util-linux).
Alpine: `apk add shadow util-linux` first.

## Moving an existing setup to the account
Plan: wiki/plans/claude-user-migration.md. As root, in order:

    C=copy-claude-files-to-user.sh
    W=switch-claude-user.sh
    sh $C YOUR_ADMIN_USER
    sh $W to-claude YOUR_ADMIN_USER

- copy: repo, private repo folder, state, ~/.claude, configs, gh,
  deploy key (+ its ssh block and known_hosts entry only). Fixes the home path in config
  files and symlinks, and renames Claude Code's project folders
  (named after the path; memory lives there). Admin copies stay.
  A second run is refused unless `--refresh` (before the switch).
- switch: admin's units off, admin's tmux "work" session ended,
  Claude's units on and checked. Any unit not active -> automatic
  rollback. Manual rollback: `sh $W back YOUR_ADMIN_USER`.

The item list (what moves) is `claude-user-items.txt`, shared by
the copy and the removal script.

## Removing the admin's old copies (#807)
7 days after the reboot test (plan step 5) the rollback copies in
the admin's home go. As root, check first (removes nothing):

    R=remove-admin-claude-copies.sh
    sh $R check YOUR_ADMIN_USER
    sh $R apply YOUR_ADMIN_USER

check prints one line per item (size or "absent"). It refuses
(exit 2, nothing removed) if: the two homes are the same, a folder
of an item resolves outside the admin's home, Claude's account
lacks a copy, an admin user unit is still enabled or active.
Shell links (~/.bashrc, ~/.bashrc.d, ~/.tmux.conf) into an item
are listed; apply refuses until they are real files. With no
account given, it reads USER= and PLANUSER= from gsu's config
(the approval queue runs it that way: wiki/queue/807.steps).

## First run of Claude Code in a new account (#107)
Pre-answers the first-run screens (onboarding, "trust this
folder?" for the home dir), so the owner only logs in:

    P=prepare-claude-first-run.sh
    sudo sh $P NEW_USER

Optional: `sudo sh $P --bypass NEW_USER` also sets
bypassPermissions as the default mode (Claude runs tools
without asking). Only for an account with no sudo rights.

It also sets the account's global git name and email (only when unset), so commits work (#425).

Then, as NEW_USER: `claude`, `/login`, open the link. The login
(OAuth in a browser) cannot be scripted. The keys it sets are not
documented settings (copied from an onboarded account): after a
Claude Code update the screens may show once more; nothing breaks.

## Default dotfiles (template)
Every new Claude account gets these, copied verbatim:
- `templates/home/tmux.conf` -> `~/.tmux.conf`
  (no status bar)
- `templates/home/bashrc.d/new.sh` -> `~/.bashrc.d/new.sh`
  (aliases: `p` edit it, `pp` reload it, `ta [N]`: attach to tmux (no N or 1),
  or follow worker N's log)

The copy script installs them only when missing, so later edits
in the account are kept. Change the defaults by editing the
template files. `~/.bashrc` must read `~/.bashrc.d/` (RHEL's
default does; the script warns if not).

## Tests
All create accounts, so they run only as root in a throwaway
container (CI: AlmaLinux 10, Debian 12):
`tests/test_create_claude_user.sh`, `tests/test_copy_claude_files_to_user.sh`,
`tests/test_prepare_claude_first_run.sh`,
`tests/test_switch_claude_user.sh` (fake systemctl).
Real run on a throwaway VM (makes and deletes 2 test accounts):
`sudo sh tests/test-user-move-on-throwaway-host.sh`.
Local: `podman run --rm -v $PWD:/t:ro,Z almalinux:10 sh /t/tests/NAME`.
