# Plan: Claude runs as its own Unix user (#8)

Status: draft (Claude, 2026-12-07). Order agreed with the user on #8:
after SELinux permissive (#6). Decision: [0024](../decisions/0024-claude-own-unix-user.md).

## Update 2026-12-08: depends on claude-comms#70
The user said go ahead (#8). gsu v4 (installed 2026-12-08) can run plan
lines itself (`$ gsu-run`). If #70 makes that the ONLY way, the claude
user needs no sudo rule at all, and the Cmnd_List work below (steps 1-3)
is dropped. What stays: the stage-dir idea (gsu copies scripts a line
names to a root-owned dir and shows their sha256 before yes), steps 4-6.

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

## Gap found 2026-12-07 (before building): files Claude can write
An exact command list is not enough. Past plans ran
`sudo sh ~/claude-setup/.../install-X.sh` and
`sudo install ~/... /usr/local/sbin/...` (sudo-audits/*.md). The line
matches, but Claude can change the script after the user read the plan.
sudoers digests (`sha256:...`, man sudoers, Digest_Spec) check only
the command binary (`/bin/sh`), not a script argument, and the man page
warns of a race when the user can write the file.
Proposed fix (decide at build time, new decision record; 0024's "can
run only what the user read" holds only with it):
- At grant, every file a plan line names under Claude's home is copied
  into a root-owned stage dir; the prompt shows each sha256 before yes.
- Plan lines must name the stage path; the rule lists those exact
  lines. Lines naming a Claude-writable file are refused.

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
