# Plan: Claude runs as its own Unix user (#8)
<!-- Index: Claude as its own Unix user (#8) -->

Status: building: step 6 left (changelog rows; sudo-window README Limits still says "todo"). Steps 1-5 done 2026-12-09 via claude-user-migration.md. Decision: [0024](../decisions/0024-claude-own-unix-user.md).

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

## Steps (gsu-run only, decided 2026-12-08: 0030; one at a time)
1. Setup script `create-claude-user.sh` (tests first, CI): makes the
   `claude` account, NOT in wheel, no sudoers rule, home 700; checks
   the admin home is 700 and claude cannot write there.
2. gsu reads plans from the claude user's state dir (root-owned copy
   at grant, as today) and its audit names the claude user.
   Built 2026-12-08 (gsu v6: `install CLAUDE_USER`, tests 36-39).
3. Migration (one gsu run, the user types gsu): create the account;
   copy repo + ~/.config/claude-setup + state; gh login for claude
   (question below); move user timers/services (linger for claude).
4. Switch: start Claude as `claude`; old timers off under the admin.
   Reboot test: Claude starts by itself as the new user.
5. Rollback (kept tested): timers back on under the admin user.
6. Changelog rows; sudo-window README Limits updated.

## Open
- Name: `claude` (Claude decided 2026-12-08: easy to read, no clash).
- gh login: DECIDED 2026-12-08 (user, #8): move today's token to the claude
  user (the admin user loses it). User: "you can decide that next time".

## Phases
Steps 1-5 are built. The changelog rows (step 6) go in the private wiki, which workers cannot write, so they stay with the manager. Left for a worker:
1. Update the sudo-window README: the Limits text that says Claude as its own user is "(todo)" (modules/claude/gsu-run/README.md) now says it is done (2026-12-09, claude-user-migration.md). Test: no "(todo)" for that line; the README still passes the wiki checks. (built: #1082)
