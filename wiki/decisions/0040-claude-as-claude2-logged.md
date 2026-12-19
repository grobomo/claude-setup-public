# 0040: claude may run as claude2, logged
<!-- Index: 0040: claude may run as claude2, logged -->

Status: accepted 2026-12-10 (user on claude-comms#107:
"Add the claude2 rule", "add robust auditing and logging").
Narrows the 0030 follow-up "claude needs no sudo rule": one
rule, target user claude2 only, never root.

## Context
Tests of a second Claude (#107) need commands run as the
claude2 user. Until now each step was a gsu round by the user.
The user wants me to run them myself, but every step logged
so none is missed.

## Options
1. Keep gsu for every claude2 step: safe, slow, user-bound.
2. sudoers rule claude -> claude2, no logging: fast, no trail.
3. Rule plus sudo I/O logs plus my own step log and an audit.
4. Third-party loggers (sudosh, sudo-logger): more parts to
   vet; sudo's own logs already cover the need.

## Choice
Option 3.
- `/etc/sudoers.d/claude-as-claude2`:
  `claude ALL=(claude2) NOPASSWD: ALL` with
  `Defaults>claude2 log_output, log_subcmds`.
  Output and child commands land in /var/log/sudo-io
  (root-only; man sudoers). auditd gets one USER_CMD record
  per run (caller uid + command), readable by group auditread.
- `tools/as-claude2 STEP CMD...`: logs the step id, then runs
  `sudo -u claude2`. A hook blocks a bare `sudo -u claude2`.
- `tools/audit-as-claude2`: every USER_CMD with claude's uid
  must match a step start (same program, 10 s). claude has no
  other sudo right, so any unmatched run is a bypass; it is
  posted on the issue. (claude cannot read the journal.)

## Limits
- log_subcmds misses shell built-ins (sudo.ws post below).
- claude2 data is no secret from me by design (#107).
- Root stays gsu-only (0030).

## Sources
- man sudoers (sudo-1.9.17-10.p2.el10_3): log_output,
  log_subcmds, iolog_dir.
- https://sudo.ws/posts/2022/05/looking-inside-sudo-shell-sessions-auditd-session-recordings-log_subcmds
- Community: Reddit, no relevant threads; GitHub/web:
  cloudposse/sudosh, alun-hub/sudo-logger (not used).
