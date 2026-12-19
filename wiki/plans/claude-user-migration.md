# Plan: move Claude to its own Unix user (#8, step 3-5)
<!-- Index: Moving Claude to its own user: steps + rollback (#8) -->

Status: building: admin-copy removal left (queue #807, remove-admin-claude-copies.sh). Steps 1-5 done, reboot test passed 2026-12-09. Parent plan:
[claude-unix-user](claude-unix-user.md); decision 0024.

## Inventory (2026-12-08, admin user today)
- Repo ~/claude-setup (2.4 MB), state ~/.local/state/claude-setup
  (1.1 MB), ~/.claude (124 MB: settings, hooks, memory, transcripts,
  Claude Code login), ~/.config/claude-setup (13 files: board, comms,
  heartbeat, digest, snapshot, ssh alerts, sudo-window, usage, VPS
  inventory, PII deny-list, sources).
- User units (enabled): claude-work, claude-wake, secretary,
  github-review, claude-usage-report, claude-code-verify,
  claude-sudo-audit-post (.path + .timer), comms-app, post-security-
  digest, post-ssh-logins, save-personal-configs, send-heartbeat.
  Linger: yes. No crontab.
- Secrets that move: gh token (user decided 2026-12-08: moves, admin
  loses it), Claude Code login, ~/.ssh/id_ed25519_vps2 (deploy key) +
  ssh config entry vps2, WireGuard nothing (root).
- Stays with the admin: own SSH keys/authorized_keys, gsu (root-owned,
  admin types it), ~/.bashrc.d gsu commands.

## Steps (gsu round 1 = steps 1-3, no service change; round 2 =
## copy --refresh, step 4, `install claude`, reboot)
1. gsu (stacked, v7): create-claude-user.sh (account `claude`, no
   wheel, home 700, linger on); `claude-sudo-window install claude`
   (PLANUSER=claude: plans from the claude user, never a window).
2. Copy (as root in the same gsu run, then chown -R claude): repo,
   state, ~/.claude, ~/.config/claude-setup, deploy key + ssh config.
   Admin copies stay until step 5 passes (rollback source).
   Script: copy-claude-files-to-user.sh (built 2026-12-08, tests
   10/10 AlmaLinux + Debian). Also moves ~/claude-setup-private,
   ~/.config/gh, ~/.local/bin/gh + claude-native, ~/.local/share/
   claude; fixes /home/ADMIN in configs + symlinks; renames
   ~/.claude/projects/-home-ADMIN* (memory is inside).
3. As claude: `gh auth status`, `claude --version`, board list, ssh
   vps2 id, secretary status: each must work before the switch.
4. Switch: admin units stopped + disabled (one command, listed);
   claude units enabled; start-claude-work as claude. Check: wake,
   secretary, comms-app on 10.66.66.1:8080, heartbeat.
5. Reboot test: Claude starts by itself as `claude`. Then remove the
   admin's gh token + Claude login (user OK'd), keep a dated backup
   of the rest for 7 days.
   PASSED 2026-12-09: reboot 16:32 CST, session as claude 16:34,
   app up, 0 failed units, audit clean. Credential removal: gsu
   plan written 16:40 CST, waiting on the user (claude-comms#8).

## Rollback (tested before step 4)
Admin units re-enabled + claude units disabled: one script,
`switch-claude-user.sh back` (built 2026-12-08, tests 7/7 with a fake
systemctl; to-claude rolls back by itself if a unit fails).
Tested for real on vps2 2026-12-08 23:15 CST:
`tests/test-user-move-on-throwaway-host.sh` 15/15 (break test 14/15).
Gap found: known_hosts is not copied. Fixed 2026-12-09
03:16 CST: only vps2's entries are copied (hashed too); test
12/12, break test caught. Note: enable-linger starts the new user's enabled
timers by itself, so `back` is the step that proves the switch.
Rollback (admin copies + script) is kept until 7 days after step 5.
Removal after that: remove-admin-claude-copies.sh via the approval
queue (#807, wiki/queue/807.steps): check, then apply.

## Open
- comms-app binds 10.66.66.1: works for any user (no root port).
- The admin's ~/.claude/CLAUDE.md (global rules) must be copied too.

## Phases
Steps 1-5 above are built (card #8, reboot test passed 2026-12-09), listed so the planner never files them again:

1. Create the claude account and install the sudo window (built: #8).
2. Copy repo, state, config and keys to the claude user (built: #8).
3. Check gh, claude, board and ssh as claude (built: #8).
4. Switch the units to claude (built: #8).
5. Reboot test (built: #8).

Only the admin-copy removal is left (queue #807, remove-admin-claude-copies.sh): it runs through the approval queue (gsu), so no worker card comes from it and it is not a numbered phase.
