# Plan: Claude runs as its own Unix user (#8)

Status: draft (Claude, 2026-12-07). Order agreed with the user on #8:
after SELinux permissive (#6). Decision: [0024](../decisions/0024-claude-own-unix-user.md).

## Why
Claude runs as the admin's wheel user today. It can edit that user's
~/.bashrc and plant a fake `sudo`/`gsu` to catch the password. The
root-owned gsu copy only raises the bar (sudo-window README, Limits).

## Target
- Admin user: in wheel, owns its home; Claude cannot write there.
- Claude user (e.g. `claude`): NOT in wheel, no `ALL` rule outside a
  window. Own home, own copy of the repo, own gh login and timers.
- Sudo window rule names the Claude user, and lists ONLY the plan's
  `$ sudo CMD ARGS` lines as exact commands (sudoers Cmnd_List,
  `man sudoers`), not `ALL`. Today the rule is
  `USER ALL=(ALL) NOTAFTER=... NOPASSWD: ALL`
  (claude-sudo-window.sh:174), so in a window Claude is full root.
- Refuse plan lines that give a shell anyway: sh/bash -c, editors,
  `sudo -s/-i`, wildcards. A line not in the list fails; Claude
  writes a new plan.
- Admin attaches with `sudo -u claude tmux attach` (short alias).

## Steps (one at a time, CI between)
1. Tests first: window rule built from a sample plan contains exactly
   those commands; shell/editor/wildcard lines are refused; visudo -c
   passes. Must fail on today's script.
2. Implement the Cmnd_List rule in claude-sudo-window.sh. CI green.
3. Break-it: plan with `bash -c ...` -> grant refuses; command not
   in plan -> sudo denies (CI container).
4. Setup script: create both accounts on a fresh server (admin in
   wheel + claude, no wheel); add to plans/setup-script.md.
5. Migration on this server (one sudo window, user runs gsu):
   useradd claude; copy state + repo; move timers/services; check
   admin's home is 700 and not writable by claude. Reboot test:
   Claude starts itself as the new user.
6. Changelog rows; sudo-window README Limits updated.

## Open
- Name of the account (default `claude`).
- gh login for the new user: same bot token or a new one (0004).
